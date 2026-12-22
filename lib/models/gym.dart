class Exercise {
  Exercise({
    required this.id,
    required this.name,
    required this.sets,
    required this.reps,
    required this.weight,
    required this.unit,
  });

  factory Exercise.fromJson(Map<String, dynamic> j) => Exercise(
    id: j['id'] as String,
    name: j['name'] as String,
    sets: (j['sets'] as num).toInt(),
    reps: (j['reps'] as num).toInt(),
    weight: (j['weight'] as num).toDouble(),
    unit: j['unit'] as String,
  );

  final String id;
  final String name;
  final int sets;
  final int reps;
  final double weight;
  final String unit; // kg | sec | m
}

class Cardio {
  Cardio({
    required this.id,
    required this.name,
    required this.target,
    required this.unit,
    required this.defaultVal,
  });

  factory Cardio.fromJson(Map<String, dynamic> j) => Cardio(
    id: j['id'] as String,
    name: j['name'] as String,
    target: j['target'] as String,
    unit: j['unit'] as String,
    defaultVal: (j['defaultVal'] as num).toDouble(),
  );

  final String id;
  final String name;
  final String target;
  final String unit;
  final double defaultVal;
}

class GymPlan {
  GymPlan({
    required this.title,
    required this.note,
    required this.exercises,
    this.cardio,
    this.cardio2,
  });

  factory GymPlan.fromJson(Map<String, dynamic> j) => GymPlan(
    title: (j['title'] as String?) ?? '',
    note: (j['note'] as String?) ?? '',
    exercises: [for (final e in j['exercises'] as List) Exercise.fromJson(e)],
    cardio: j['cardio'] == null ? null : Cardio.fromJson(j['cardio']),
    cardio2: j['cardio2'] == null ? null : Cardio.fromJson(j['cardio2']),
  );

  final String title;
  final String note;
  final List<Exercise> exercises;
  final Cardio? cardio;
  final Cardio? cardio2;

  List<Cardio> get allCardio => [?cardio, ?cardio2];
}

class SetData {
  const SetData({
    required this.reps,
    required this.weight,
    this.done = false,
    this.isPR = false,
  });

  factory SetData.fromJson(Map<String, dynamic> j) => SetData(
    reps: (j['reps'] as num).toInt(),
    weight: (j['weight'] as num).toDouble(),
    done: (j['done'] as bool?) ?? false,
    isPR: (j['isPR'] as bool?) ?? false,
  );

  final int reps;
  final double weight;
  final bool done;
  final bool isPR;

  SetData copyWith({int? reps, double? weight, bool? done, bool? isPR}) =>
      SetData(
        reps: reps ?? this.reps,
        weight: weight ?? this.weight,
        done: done ?? this.done,
        isPR: isPR ?? this.isPR,
      );
}

class CardioData {
  const CardioData({required this.actual, this.done = false});
  final double actual;
  final bool done;
}

class GymDay {
  GymDay({
    Map<String, SetData>? sets,
    Map<String, CardioData>? cardio,
    Map<String, String>? notes,
  }) : sets = sets ?? {},
       cardio = cardio ?? {},
       notes = notes ?? {};

  factory GymDay.fromJson(Map<String, dynamic> j) => GymDay(
    sets: {
      for (final e in (j['sets'] as Map).entries)
        e.key as String: SetData.fromJson(e.value),
    },
    cardio: {
      for (final e in (j['cardio'] as Map).entries)
        e.key as String: CardioData(
          actual: (e.value['actual'] as num).toDouble(),
          done: e.value['done'] as bool,
        ),
    },
    notes: {
      for (final e in (j['notes'] as Map).entries)
        e.key as String: e.value as String,
    },
  );

  final Map<String, SetData> sets; // key: '<exerciseId>_<setIndex>'
  final Map<String, CardioData> cardio; // key: cardio id
  final Map<String, String> notes; // key: exercise id
}
