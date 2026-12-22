import 'package:flutter_test/flutter_test.dart';
import 'package:personal_tracker_app/core/dates.dart';
import 'package:personal_tracker_app/models/gym.dart';
import 'package:personal_tracker_app/models/schedule.dart';
import 'package:personal_tracker_app/models/todo.dart';
import 'package:personal_tracker_app/state/day_progress.dart';

import 'support.dart';

Block b(
  String time, {
  List<Item> items = const [],
  bool gym = false,
  bool bookend = false,
}) => Block(
  time: time,
  label: time,
  title: 't',
  isGym: gym,
  gymKey: gym ? 'Upper Push' : '',
  isBookend: bookend,
  items: items,
);

Item it(
  String id, {
  String type = 'task',
  String? macro,
  bool readonly = false,
}) => Item(id: id, label: id, type: type, macro: macro, readonly: readonly);

void main() {
  group('dates', () {
    test('Monday is 0, Sunday is 6', () {
      expect(dateToDow(DateTime(2026, 12, 21)), 0); // Mon
      expect(dateToDow(DateTime(2026, 12, 27)), 6); // Sun
    });
    test(
      'weekStartOf returns that week\'s Monday, across month and year ends',
      () {
        expect(toDateStr(weekStartOf(DateTime(2026, 12, 27))), '2026-12-21');
        expect(toDateStr(weekStartOf(DateTime(2027, 1, 1))), '2026-12-28');
        expect(toDateStr(weekStartOf(DateTime(2026, 3, 1))), '2026-02-23');
      },
    );
    test(
      'addDays crosses months',
      () => expect(toDateStr(addDays(DateTime(2026, 12, 30), 3)), '2027-01-02'),
    );
    test(
      'toDateStr pads',
      () => expect(toDateStr(DateTime(2026, 1, 5)), '2026-01-05'),
    );
  });

  group('models', () {
    test('Block.minutes handles 24:00 as end of day', () {
      expect(b('07:20').minutes, 440);
      expect(b('24:00').minutes, 1440);
    });
    test('Item.waterMl reads the leading number of macro', () {
      expect(it('w', type: 'water', macro: '500ml').waterMl, 500);
      expect(it('w', macro: null).waterMl, 0);
      expect(it('w', macro: '~430 kcal').waterMl, 0);
    });
    test('Block.fromJson tolerates missing optional fields', () {
      final blk = Block.fromJson({'time': '07:00', 'title': 'x'});
      expect(blk.items, isEmpty);
      expect(blk.note, '');
    });
    test('GymPlan parses ints and doubles and optional cardio', () {
      final plan = GymPlan.fromJson(upperPush);
      expect(plan.exercises[0].weight, 32.0);
      expect(plan.exercises[1].weight, 38.75);
      expect(plan.allCardio.map((c) => c.id), ['cardio']);
    });
    test('Todo overdue only when open and due before today', () {
      final today = DateTime(2026, 12, 22);
      Todo t({String? due, bool done = false}) =>
          Todo(id: 1, title: 't', due: due, done: done);
      expect(t(due: '2026-12-21').isOverdue(today), isTrue);
      expect(t(due: '2026-12-22').isOverdue(today), isFalse);
      expect(t(due: '2026-12-21', done: true).isOverdue(today), isFalse);
      expect(t().isOverdue(today), isFalse);
    });
  });

  group('dayProgress', () {
    final plans = {'Upper Push': GymPlan.fromJson(upperPush)};

    test('counts non-readonly items and ignores bookends', () {
      final blocks = [
        b('07:00', items: [it('a'), it('b'), it('ro', readonly: true)]),
        b('00:00', items: [it('x')], bookend: true),
      ];
      final p = dayProgress(blocks, plans, {
        'a': const CheckState(done: true),
      }, GymDay());
      expect((p.done, p.total), (1, 2));
      expect(p.percent, 50);
    });

    test('water counts even when readonly, and sums ml for ticked cups', () {
      final blocks = [
        b(
          '08:00',
          items: [
            it('w1', type: 'water', macro: '500ml'),
            it('w2', type: 'water', macro: '300ml'),
          ],
        ),
      ];
      final p = dayProgress(blocks, plans, {
        'w1': const CheckState(done: true),
      }, GymDay());
      expect((p.done, p.total, p.waterMl), (1, 2, 500));
    });

    test(
      'gym block counts every set plus cardio, but only its water items',
      () {
        final blocks = [
          b(
            '07:20',
            gym: true,
            items: [
              it('t1'),
              it('gw', type: 'water', macro: '250ml'),
            ],
          ),
        ];
        final gym = GymDay(
          sets: {
            'cp_0': const SetData(reps: 10, weight: 32, done: true),
            'cp_1': const SetData(reps: 10, weight: 32),
          },
          cardio: {'cardio': const CardioData(actual: 1500, done: true)},
        );
        final p = dayProgress(blocks, plans, {
          't1': const CheckState(done: true),
          'gw': const CheckState(done: true),
        }, gym);
        // sets: cp 2 + te 1 = 3, cardio 1, water 1 (the t1 task is not counted in a gym block)
        expect(p.total, 5);
        expect(p.done, 3); // cp_0, cardio, water
        expect(p.waterMl, 250);
      },
    );

    test('unknown gym plan contributes nothing', () {
      final p = dayProgress([b('07:20', gym: true)], {}, {}, GymDay());
      expect(p.total, 0);
      expect(p.percent, 0);
    });
  });

  group('nowIndex', () {
    final blocks = [
      b('00:00', bookend: true),
      b('07:00'),
      b('09:00'),
      b('12:00'),
      b('24:00', bookend: true),
    ];
    test('picks the last block that has started', () {
      expect(nowIndex(blocks, 7 * 60), 1);
      expect(nowIndex(blocks, 10 * 60), 2);
      expect(nowIndex(blocks, 23 * 60 + 59), 3);
    });
    test(
      'before the first block falls back to 0',
      () => expect(nowIndex(blocks, 60), 0),
    );
    test('skips bookends', () => expect(nowIndex(blocks, 1439), 3));
  });
}
