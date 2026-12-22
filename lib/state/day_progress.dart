import '../models/gym.dart';
import '../models/schedule.dart';

class DayProgress {
  const DayProgress({this.done = 0, this.total = 0, this.waterMl = 0});
  final int done;
  final int total;
  final int waterMl;

  int get percent => total > 0 ? (done / total * 100).round() : 0;
}

/// Counts a day's ticks, gym sets and cardio — the same rules as the web app:
/// gym blocks count their sets/cardio (plus water items); other blocks count
/// every non-read-only item.
DayProgress dayProgress(
  List<Block> blocks,
  Map<String, GymPlan> plans,
  Map<String, CheckState> checks,
  GymDay gym,
) {
  var done = 0, total = 0, waterMl = 0;

  void water(Item it) {
    total++;
    if (checks[it.id]?.done ?? false) {
      done++;
      waterMl += it.waterMl;
    }
  }

  for (final b in blocks) {
    if (b.isBookend) continue;
    if (b.isGym) {
      final plan = plans[b.gymKey];
      if (plan != null) {
        for (final ex in plan.exercises) {
          for (var si = 0; si < ex.sets; si++) {
            total++;
            if (gym.sets['${ex.id}_$si']?.done ?? false) done++;
          }
        }
        for (final c in plan.allCardio) {
          total++;
          if (gym.cardio[c.id]?.done ?? false) done++;
        }
      }
      for (final it in b.items.where((i) => i.type == 'water')) {
        water(it);
      }
    } else {
      for (final it in b.items) {
        if (it.type == 'water') {
          water(it);
        } else if (!it.readonly) {
          total++;
          if (checks[it.id]?.done ?? false) done++;
        }
      }
    }
  }
  return DayProgress(done: done, total: total, waterMl: waterMl);
}

/// Index of the block that is current at [nowMinutes] (minutes since midnight).
/// Falls back to 0 when nothing has started yet.
int nowIndex(List<Block> blocks, int nowMinutes) {
  var last = -1;
  for (var i = 0; i < blocks.length; i++) {
    if (blocks[i].isBookend) continue;
    if (blocks[i].minutes <= nowMinutes) last = i;
  }
  return last == -1 ? 0 : last;
}
