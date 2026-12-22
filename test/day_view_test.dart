import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_tracker_app/core/theme.dart';
import 'package:personal_tracker_app/models/gym.dart';
import 'package:personal_tracker_app/screens/today/day_view.dart';

import 'support.dart';

final plans = {'Upper Push': GymPlan.fromJson(upperPush)};

Future<FakeServer> pumpDay(
  WidgetTester tester,
  FakeServer s, {
  bool isToday = false,
}) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(),
      home: Scaffold(
        body: DayView(
          api: s.api,
          plans: plans,
          date: '2026-12-21',
          dow: 0,
          isToday: isToday,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return s;
}

Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

FakeServer gymServer() =>
    dayServer(
        blocks: [
          block(
            '07:00',
            'Morning',
            items: [
              item('b1', 'Banana', type: 'meal'),
              item('w1', '500ml', type: 'water', macro: '500ml'),
            ],
          ),
          block('07:20', 'GYM', gym: true),
        ],
      )
      ..on('POST /api/checks', {'done': true, 'timestamp': '07:05'})
      ..on('POST /api/gym/set', {'isPR': false})
      ..on('POST /api/gym/set-done', {'done': true, 'isPR': false})
      ..on('POST /api/weight', {'ok': true});

Finder sets(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(TextField),
);

void main() {
  testWidgets('shows schedule, items and progress', (tester) async {
    await pumpDay(tester, gymServer());
    expect(find.text('Morning'), findsOneWidget);
    expect(find.text('Banana'), findsOneWidget);
    expect(find.text('REGULAR'), findsOneWidget);
    // Banana + water + 2 sets of Chest Press + 1 Triceps set + rowing = 6 tasks.
    expect(find.text('6'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('ticking an item saves it and updates progress and water', (
    tester,
  ) async {
    final s = await pumpDay(tester, gymServer());
    await tester.tap(find.text('500ml').first);
    await tester.pumpAndSettle();
    expect(s.bodyOf(s.where('POST /api/checks').single)['key'], 'w1');
    expect(
      find.text('500ml'),
      findsNWidgets(3),
    ); // item label, its macro, and the WATER tile
    expect(find.text('17%'), findsOneWidget); // 1 of 6
    expect(find.text('07:05'), findsOneWidget); // server timestamp
    await unmount(tester);
  });

  testWidgets('a failed save shows the error and undoes the tick', (
    tester,
  ) async {
    final s = gymServer()
      ..on('POST /api/checks', {
        'error': 'Cannot reach the server',
      }, status: 500);
    await pumpDay(tester, s);
    await tester.tap(find.text('Banana'));
    await tester.pumpAndSettle();
    expect(find.text('Cannot reach the server'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets(
    'reps and weight fields cap input, and confirming a set saves it and starts the rest timer',
    (tester) async {
      final s = await pumpDay(tester, gymServer());
      await tester.tap(find.text('Chest Press'));
      await tester.pumpAndSettle();

      final fields = sets('cp_0');
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.at(0), '1234');
      await tester.enterText(fields.at(1), '38.756');
      await tester.pump();
      expect(tester.widget<TextField>(fields.at(0)).controller!.text, '12');
      expect(tester.widget<TextField>(fields.at(1)).controller!.text, '38.75');

      await tester.tap(find.text('CONFIRM SET 1'));
      await tester.pump(); // optimistic state
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      final body = s.bodyOf(s.where('POST /api/gym/set-done').single);
      expect(
        (body['reps'], body['weight'], body['exName']),
        (12, 38.75, 'Chest Press'),
      );
      expect(find.text('✓ SET 1 DONE'), findsOneWidget);
      expect(find.text('1:30'), findsOneWidget); // rest timer badge

      await unmount(tester);
    },
  );

  testWidgets(
    'weight and reps default to the plan, and empty fields fall back to it',
    (tester) async {
      final s = await pumpDay(tester, gymServer());
      await tester.tap(find.text('Triceps Press'));
      await tester.pumpAndSettle();
      final f = sets('te_0');
      expect(tester.widget<TextField>(f.at(0)).controller!.text, '10');
      expect(tester.widget<TextField>(f.at(1)).controller!.text, '38.75');
      await tester.enterText(f.at(0), '');
      await tester.tap(find.text('CONFIRM SET 1'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(s.bodyOf(s.where('POST /api/gym/set-done').single)['reps'], 10);
      await unmount(tester);
    },
  );

  testWidgets('editing reps and leaving the field saves without confirming', (
    tester,
  ) async {
    final s = await pumpDay(tester, gymServer());
    await tester.tap(find.text('Chest Press'));
    await tester.pumpAndSettle();
    await tester.enterText(sets('cp_1').at(0), '12');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final body = s.bodyOf(s.where('POST /api/gym/set').single);
    expect((body['setIndex'], body['reps']), (1, 12));
    expect(s.where('POST /api/gym/set-done'), isEmpty);
    await unmount(tester);
  });

  testWidgets('weigh-in saves a rounded value; out-of-range snaps back', (
    tester,
  ) async {
    final s = await pumpDay(tester, gymServer());
    final box = find.descendant(
      of: find.byKey(const ValueKey('2026-12-21')),
      matching: find.byType(TextField),
    );
    await tester.enterText(box, '80.4');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(s.bodyOf(s.where('POST /api/weight').single)['weight'], 80.4);

    await tester.enterText(box, '999');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(s.where('POST /api/weight').length, 1); // not saved
    expect(
      tester.widget<TextField>(box).controller!.text,
      '80.4',
    ); // snapped back
    await unmount(tester);
  });

  testWidgets('today shows the NOW banner and button', (tester) async {
    await pumpDay(tester, gymServer(), isToday: true);
    expect(find.textContaining('NOW —'), findsOneWidget);
    expect(find.text('NOW'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('load error offers retry', (tester) async {
    final s = dayServer()
      ..on('GET /api/schedule', {
        'error': 'Server error (HTTP 502)',
      }, status: 502);
    await pumpDay(tester, s);
    expect(find.textContaining('Server error (HTTP 502)'), findsOneWidget);
    s.on('GET /api/schedule', [block('07:00', 'Recovered')]);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Recovered'), findsOneWidget);
    await unmount(tester);
  });
}
