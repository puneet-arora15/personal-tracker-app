import 'package:flutter/foundation.dart';

import '../core/api.dart';
import '../core/dates.dart';
import '../models/gym.dart';
import '../models/schedule.dart';

class WeightPoint {
  const WeightPoint(this.date, this.weight);
  final String date;
  final double weight;
}

/// Everything shown for one date: schedule, ticks, gym log and weigh-in.
/// Changes are applied optimistically and rolled back if the server refuses.
class DayController extends ChangeNotifier {
  DayController(this.api, this.date);

  final ApiClient api;
  final String date;

  List<Block> blocks = [];
  Map<String, CheckState> checks = {};
  GymDay gym = GymDay();
  double? weight;
  List<WeightPoint> history = [];
  bool loading = true;
  String? loadError;

  /// Called with a message when a save fails (the UI shows a snackbar).
  void Function(String message)? onError;

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _fail(Object e) {
    onError?.call(e.toString());
    _notify();
  }

  String get _historyFrom => toDateStr(addDays(DateTime.parse(date), -29));

  Future<void> load() async {
    loading = true;
    loadError = null;
    _notify();
    try {
      final r = await Future.wait<dynamic>([
        api.get('/schedule', query: {'date': date}),
        api.get('/checks', query: {'date': date}),
        api.get('/gym', query: {'date': date}),
        api.get('/weight', query: {'date': date}),
        api.get('/weight', query: {'from': _historyFrom, 'days': '30'}),
      ]);
      blocks = [for (final b in r[0] as List) Block.fromJson(b)];
      checks = {
        for (final e in (r[1] as Map).entries)
          e.key as String: CheckState(
            done: e.value['done'] as bool,
            timestamp: (e.value['timestamp'] as String?) ?? '',
          ),
      };
      gym = GymDay.fromJson(r[2]);
      weight = (r[3]['weight'] as num?)?.toDouble();
      history = _points(r[4]);
    } catch (e) {
      loadError = e.toString();
    }
    loading = false;
    _notify();
  }

  List<WeightPoint> _points(dynamic rows) => [
    for (final w in rows as List)
      WeightPoint(w['date'] as String, (w['weight'] as num).toDouble()),
  ];

  // ── Ticks ─────────────────────────────────────────────────────────────────

  Future<void> toggleCheck(int dow, Item item) async {
    final wasDone = checks[item.id]?.done ?? false;
    if (wasDone) {
      checks = {...checks}..remove(item.id);
    } else {
      checks = {...checks, item.id: const CheckState(done: true)};
    }
    _notify();
    try {
      final r = await api.post('/checks', {
        'date': date,
        'dow': dow,
        'key': item.id,
        'label': item.label,
        'type': item.type,
      });
      if (r['done'] == true) {
        checks = {
          ...checks,
          item.id: CheckState(
            done: true,
            timestamp: (r['timestamp'] as String?) ?? '',
          ),
        };
      } else {
        checks = {...checks}..remove(item.id);
      }
    } catch (e) {
      checks = {...checks};
      wasDone
          ? checks[item.id] = const CheckState(done: true)
          : checks.remove(item.id);
      _fail(e);
      return;
    }
    _notify();
  }

  // ── Gym ───────────────────────────────────────────────────────────────────

  static String setKey(String exerciseId, int setIndex) =>
      '${exerciseId}_$setIndex';

  Map<String, Object> _setBody(
    int dow,
    Exercise ex,
    int si,
    int reps,
    double weight,
  ) => {
    'date': date,
    'dow': dow,
    'exercise': ex.id,
    'setIndex': si,
    'reps': reps,
    'weight': weight,
    'unit': ex.unit,
    'planReps': ex.reps,
    'planWeight': ex.weight,
  };

  SetData setData(Exercise ex, int si) =>
      gym.sets[setKey(ex.id, si)] ?? SetData(reps: ex.reps, weight: ex.weight);

  void _putSet(Exercise ex, int si, SetData d) {
    gym.sets[setKey(ex.id, si)] = d;
    _notify();
  }

  /// Saves reps/weight for a set without marking it done.
  Future<void> updateSet(
    int dow,
    Exercise ex,
    int si,
    int reps,
    double weight,
  ) async {
    final prev = gym.sets[setKey(ex.id, si)];
    final isPR = reps > ex.reps || weight > ex.weight;
    _putSet(
      ex,
      si,
      setData(ex, si).copyWith(reps: reps, weight: weight, isPR: isPR),
    );
    try {
      await api.post('/gym/set', _setBody(dow, ex, si, reps, weight));
    } catch (e) {
      prev == null
          ? gym.sets.remove(setKey(ex.id, si))
          : gym.sets[setKey(ex.id, si)] = prev;
      _fail(e);
    }
  }

  /// Toggles a set's done flag. Returns whether it is done afterwards.
  Future<bool> toggleSetDone(
    int dow,
    Exercise ex,
    int si,
    int reps,
    double weight,
  ) async {
    final prev = setData(ex, si);
    final isPR = reps > ex.reps || weight > ex.weight;
    _putSet(
      ex,
      si,
      prev.copyWith(reps: reps, weight: weight, done: !prev.done, isPR: isPR),
    );
    try {
      final r = await api.post('/gym/set-done', {
        ..._setBody(dow, ex, si, reps, weight),
        'exName': ex.name,
      });
      _putSet(
        ex,
        si,
        setData(
          ex,
          si,
        ).copyWith(done: r['done'] as bool, isPR: r['isPR'] as bool),
      );
      return r['done'] as bool;
    } catch (e) {
      _putSet(ex, si, prev);
      _fail(e);
      return prev.done;
    }
  }

  Map<String, Object> _cardioBody(int dow, Cardio c, double actual) => {
    'date': date,
    'dow': dow,
    'cardioId': c.id,
    'name': c.name,
    'actual': actual,
    'planVal': c.defaultVal,
    'unit': c.unit,
  };

  CardioData cardioData(Cardio c) =>
      gym.cardio[c.id] ?? CardioData(actual: c.defaultVal);

  Future<void> updateCardio(int dow, Cardio c, double actual) async {
    final prev = gym.cardio[c.id];
    gym.cardio[c.id] = CardioData(actual: actual, done: cardioData(c).done);
    _notify();
    try {
      await api.post('/gym/cardio', _cardioBody(dow, c, actual));
    } catch (e) {
      prev == null ? gym.cardio.remove(c.id) : gym.cardio[c.id] = prev;
      _fail(e);
    }
  }

  Future<void> toggleCardioDone(int dow, Cardio c, double actual) async {
    final prev = cardioData(c);
    gym.cardio[c.id] = CardioData(actual: actual, done: !prev.done);
    _notify();
    try {
      final r = await api.post('/gym/cardio-done', _cardioBody(dow, c, actual));
      gym.cardio[c.id] = CardioData(actual: actual, done: r['done'] as bool);
    } catch (e) {
      gym.cardio[c.id] = prev;
      _fail(e);
    }
    _notify();
  }

  Future<void> saveNote(String exerciseId, String note) async {
    gym.notes[exerciseId] = note;
    try {
      await api.post('/gym/note', {
        'date': date,
        'exercise': exerciseId,
        'note': note,
      });
    } catch (e) {
      _fail(e);
    }
  }

  // ── Weigh-in ──────────────────────────────────────────────────────────────

  /// Mean of the previous 7 logged days (excluding today); null with fewer than 2.
  double? get avg7 {
    final recent = history.where((p) => p.date.compareTo(date) < 0).toList();
    final last7 = recent.length > 7
        ? recent.sublist(recent.length - 7)
        : recent;
    if (last7.length < 2) return null;
    return last7.fold<double>(0, (s, p) => s + p.weight) / last7.length;
  }

  /// Saves today's weight in kg; null clears it.
  Future<void> saveWeight(double? kg) async {
    final prev = weight;
    weight = kg;
    _notify();
    try {
      await api.post('/weight', {'date': date, 'weight': kg});
      history = _points(
        await api.get('/weight', query: {'from': _historyFrom, 'days': '30'}),
      );
    } catch (e) {
      weight = prev;
      _fail(e);
      return;
    }
    _notify();
  }
}
