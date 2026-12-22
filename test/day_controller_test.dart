import 'package:flutter_test/flutter_test.dart';
import 'package:personal_tracker_app/models/gym.dart';
import 'package:personal_tracker_app/models/schedule.dart';
import 'package:personal_tracker_app/state/day_controller.dart';

import 'support.dart';

const date = '2026-12-21';

Future<(DayController, FakeServer)> loaded(FakeServer s) async {
  final c = DayController(s.api, date);
  await c.load();
  return (c, s);
}

final plan = GymPlan.fromJson(upperPush);

void main() {
  group('load', () {
    test('parses schedule, ticks, gym and weight', () async {
      final s = dayServer(
        blocks: [
          block(
            '07:00',
            'Morning',
            items: [item('b1', 'Banana', type: 'meal')],
          ),
        ],
        checks: {
          'b1': {'done': true, 'timestamp': '07:05'},
        },
        gym: {
          'sets': {
            'cp_0': {'reps': 12, 'weight': 32.5, 'done': true, 'isPR': true},
          },
          'cardio': {
            'cardio': {'actual': 1600, 'done': false},
          },
          'notes': {'cp': 'felt strong'},
        },
      );
      s.onRequest(
        'GET /api/weight',
        (req) => req.url.queryParameters.containsKey('from')
            ? (
                status: 200,
                body: [
                  {'date': '2026-12-19', 'weight': 80.4},
                  {'date': '2026-12-20', 'weight': 80.2},
                ],
              )
            : (status: 200, body: {'weight': 80.1}),
      );
      final (c, _) = await loaded(s);
      expect(c.loading, isFalse);
      expect(c.loadError, isNull);
      expect(c.blocks.single.items.single.label, 'Banana');
      expect(c.checks['b1']!.timestamp, '07:05');
      expect(c.gym.sets['cp_0']!.isPR, isTrue);
      expect(c.gym.cardio['cardio']!.actual, 1600);
      expect(c.gym.notes['cp'], 'felt strong');
      expect(c.weight, 80.1);
      expect(c.history.length, 2);
    });

    test('history window is the 30 days ending on the date', () async {
      final (_, s) = await loaded(dayServer());
      final q = s.requests
          .where((r) => r.url.queryParameters.containsKey('from'))
          .single
          .url
          .queryParameters;
      expect(q, {'from': '2026-11-22', 'days': '30'});
    });

    test('a failing request sets loadError', () async {
      final s = dayServer()
        ..on('GET /api/schedule', {'error': 'boom'}, status: 500);
      final (c, _) = await loaded(s);
      expect(c.loadError, 'boom');
      expect(c.loading, isFalse);
    });
  });

  group('ticks', () {
    final banana = Item(id: 'b1', label: 'Banana', type: 'meal');

    test('tick on: optimistic, then takes the server timestamp', () async {
      final s = dayServer()
        ..on('POST /api/checks', {'done': true, 'timestamp': '07:05'});
      final (c, _) = await loaded(s);
      final f = c.toggleCheck(0, banana);
      expect(c.checks['b1']!.done, isTrue); // before the server answers
      await f;
      expect(c.checks['b1']!.timestamp, '07:05');
      expect(s.bodyOf(s.where('POST /api/checks').single), {
        'date': date,
        'dow': 0,
        'key': 'b1',
        'label': 'Banana',
        'type': 'meal',
      });
    });

    test('tick off removes it', () async {
      final s = dayServer(
        checks: {
          'b1': {'done': true, 'timestamp': '07:05'},
        },
      )..on('POST /api/checks', {'done': false});
      final (c, _) = await loaded(s);
      await c.toggleCheck(0, banana);
      expect(c.checks.containsKey('b1'), isFalse);
    });

    test('failed tick rolls back and reports the error', () async {
      final s = dayServer()
        ..on('POST /api/checks', {'error': 'down'}, status: 500);
      final (c, _) = await loaded(s);
      String? shown;
      c.onError = (m) => shown = m;
      await c.toggleCheck(0, banana);
      expect(c.checks.containsKey('b1'), isFalse);
      expect(shown, 'down');
    });

    test('failed untick restores the tick', () async {
      final s = dayServer(
        checks: {
          'b1': {'done': true, 'timestamp': '07:05'},
        },
      )..on('POST /api/checks', {'error': 'down'}, status: 500);
      final (c, _) = await loaded(s);
      await c.toggleCheck(0, banana);
      expect(c.checks['b1']!.done, isTrue);
    });
  });

  group('gym', () {
    final ex = plan.exercises[0]; // 2 × 10 @ 32kg

    test('setData falls back to the plan', () async {
      final (c, _) = await loaded(dayServer());
      expect((c.setData(ex, 0).reps, c.setData(ex, 0).weight), (10, 32.0));
    });

    test('updateSet sends plan values and flags a PR', () async {
      final s = dayServer()..on('POST /api/gym/set', {'isPR': true});
      final (c, _) = await loaded(s);
      await c.updateSet(0, ex, 1, 12, 32);
      expect(c.setData(ex, 1).reps, 12);
      expect(c.setData(ex, 1).isPR, isTrue);
      expect(s.bodyOf(s.where('POST /api/gym/set').single), {
        'date': date,
        'dow': 0,
        'exercise': 'cp',
        'setIndex': 1,
        'reps': 12,
        'weight': 32.0,
        'unit': 'kg',
        'planReps': 10,
        'planWeight': 32.0,
      });
    });

    test('updateSet rejected by the server rolls back', () async {
      final s = dayServer()
        ..on('POST /api/gym/set', {
          'error': 'reps must be a whole number 0–99',
        }, status: 400);
      final (c, _) = await loaded(s);
      String? shown;
      c.onError = (m) => shown = m;
      await c.updateSet(0, ex, 0, 99, 32);
      expect(c.gym.sets.containsKey('cp_0'), isFalse);
      expect(shown, contains('reps'));
    });

    test(
      'toggleSetDone returns the new state and applies the server PR flag',
      () async {
        final s = dayServer()
          ..on('POST /api/gym/set-done', {'done': true, 'isPR': true});
        final (c, _) = await loaded(s);
        expect(await c.toggleSetDone(0, ex, 0, 12, 32), isTrue);
        expect(c.setData(ex, 0).done, isTrue);
        expect(c.setData(ex, 0).isPR, isTrue);
        expect(
          s.bodyOf(s.where('POST /api/gym/set-done').single)['exName'],
          'Chest Press',
        );
      },
    );

    test(
      'toggleSetDone failure restores previous state and reports not done',
      () async {
        final s = dayServer()
          ..on('POST /api/gym/set-done', {'error': 'x'}, status: 500);
        final (c, _) = await loaded(s);
        c.onError = (_) {};
        expect(await c.toggleSetDone(0, ex, 0, 10, 32), isFalse);
        expect(c.setData(ex, 0).done, isFalse);
      },
    );

    test('un-confirming a done set', () async {
      final s = dayServer(
        gym: {
          'sets': {
            'cp_0': {'reps': 10, 'weight': 32, 'done': true, 'isPR': false},
          },
          'cardio': {},
          'notes': {},
        },
      )..on('POST /api/gym/set-done', {'done': false, 'isPR': false});
      final (c, _) = await loaded(s);
      expect(await c.toggleSetDone(0, ex, 0, 10, 32), isFalse);
    });

    test('cardio update and done', () async {
      final cardio = plan.cardio!;
      final s = dayServer()
        ..on('POST /api/gym/cardio', {'ok': true})
        ..on('POST /api/gym/cardio-done', {'done': true});
      final (c, _) = await loaded(s);
      await c.updateCardio(0, cardio, 1600);
      expect(c.cardioData(cardio).actual, 1600);
      await c.toggleCardioDone(0, cardio, 1600);
      expect(c.cardioData(cardio).done, isTrue);
      expect(
        s.bodyOf(s.where('POST /api/gym/cardio-done').single)['planVal'],
        1500.0,
      );
    });

    test('notes are saved', () async {
      final s = dayServer()..on('POST /api/gym/note', {'ok': true});
      final (c, _) = await loaded(s);
      await c.saveNote('cp', 'good form');
      expect(c.gym.notes['cp'], 'good form');
      expect(s.bodyOf(s.where('POST /api/gym/note').single), {
        'date': date,
        'exercise': 'cp',
        'note': 'good form',
      });
    });
  });

  group('weight', () {
    List<Object> hist(List<double> w) => [
      for (var i = 0; i < w.length; i++)
        {
          'date': '2026-12-${(10 + i).toString().padLeft(2, '0')}',
          'weight': w[i],
        },
    ];

    Future<DayController> withHistory(List<double> w) async {
      final s = dayServer();
      s.onRequest(
        'GET /api/weight',
        (req) => req.url.queryParameters.containsKey('from')
            ? (status: 200, body: hist(w))
            : (status: 200, body: {'weight': null}),
      );
      return (await loaded(s)).$1;
    }

    test(
      'avg7 needs 2+ earlier days, uses the last 7 before the date',
      () async {
        expect((await withHistory([80])).avg7, isNull);
        expect((await withHistory([80, 81])).avg7, 80.5);
        final many = await withHistory([
          70,
          70,
          80,
          80,
          80,
          80,
          80,
          80,
          80,
        ]); // last 7 are all 80
        expect(many.avg7, 80);
      },
    );

    test('avg7 excludes the viewed date and later', () async {
      final s = dayServer();
      s.onRequest(
        'GET /api/weight',
        (req) => req.url.queryParameters.containsKey('from')
            ? (
                status: 200,
                body: [
                  {'date': '2026-12-19', 'weight': 80.0},
                  {'date': '2026-12-20', 'weight': 82.0},
                  {'date': date, 'weight': 100.0},
                  {'date': '2026-12-22', 'weight': 100.0},
                ],
              )
            : (status: 200, body: {'weight': 100.0}),
      );
      expect((await loaded(s)).$1.avg7, 81.0);
    });

    test('saveWeight posts, refreshes history, and null clears', () async {
      final s = dayServer()..on('POST /api/weight', {'ok': true});
      final (ctl, _) = await loaded(s);
      await ctl.saveWeight(80.4);
      expect(ctl.weight, 80.4);
      expect(s.bodyOf(s.where('POST /api/weight').single), {
        'date': date,
        'weight': 80.4,
      });
      await ctl.saveWeight(null);
      expect(ctl.weight, isNull);
      expect(s.bodyOf(s.where('POST /api/weight').last), {
        'date': date,
        'weight': null,
      });
    });

    test('failed save restores the previous weight', () async {
      final s = dayServer()
        ..on('POST /api/weight', {'error': 'x'}, status: 500);
      s.onRequest(
        'GET /api/weight',
        (req) => req.url.queryParameters.containsKey('from')
            ? (status: 200, body: <Object>[])
            : (status: 200, body: {'weight': 80.0}),
      );
      final (ctl, _) = await loaded(s);
      ctl.onError = (_) {};
      await ctl.saveWeight(90);
      expect(ctl.weight, 80.0);
    });
  });
}
