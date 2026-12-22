import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/input_formatters.dart';
import '../../core/theme.dart';
import '../../models/gym.dart';
import '../../state/day_controller.dart';

const restSeconds = 90;

class GymSection extends StatelessWidget {
  const GymSection({
    super.key,
    required this.plan,
    required this.controller,
    required this.dow,
  });

  final GymPlan plan;
  final DayController controller;
  final int dow;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          plan.note,
          style: const TextStyle(fontSize: 11, color: C.dim2, height: 1.5),
        ),
      ),
      for (final ex in plan.exercises)
        ExerciseCard(exercise: ex, controller: controller, dow: dow),
      for (final c in plan.allCardio)
        CardioCard(cardio: c, controller: controller, dow: dow),
    ],
  );
}

BoxDecoration _cardBox(Color border) => BoxDecoration(
  color: C.card,
  border: Border.all(color: border),
  borderRadius: BorderRadius.circular(8),
);

Widget _statusBox(Color color, bool filled) => Container(
  width: 14,
  height: 14,
  decoration: BoxDecoration(
    color: filled ? color : Colors.transparent,
    border: Border.all(color: filled ? color : C.border2, width: 1.5),
    borderRadius: BorderRadius.circular(3),
  ),
  child: filled ? const Icon(Icons.check, size: 10, color: Colors.black) : null,
);

class ExerciseCard extends StatefulWidget {
  const ExerciseCard({
    super.key,
    required this.exercise,
    required this.controller,
    required this.dow,
  });

  final Exercise exercise;
  final DayController controller;
  final int dow;

  @override
  State<ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends State<ExerciseCard> {
  bool open = false;
  int? restLeft; // null = idle, >0 counting, 0 = go
  DateTime? _restStart;
  Timer? _timer;
  Timer? _noteTimer;
  late final note = TextEditingController(
    text: widget.controller.gym.notes[widget.exercise.id] ?? '',
  );

  Exercise get ex => widget.exercise;
  DayController get c => widget.controller;

  @override
  void dispose() {
    _timer?.cancel();
    _noteTimer?.cancel();
    note.dispose();
    super.dispose();
  }

  void startRest() {
    _timer?.cancel();
    _restStart = DateTime.now();
    setState(() => restLeft = restSeconds);
    // Wall-clock based so a throttled background tab still shows the right value on resume.
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      final left =
          (restSeconds - DateTime.now().difference(_restStart!).inSeconds)
              .clamp(0, restSeconds);
      if (mounted) setState(() => restLeft = left);
      if (left == 0) _timer?.cancel();
    });
  }

  void _noteChanged(String v) {
    _noteTimer?.cancel();
    _noteTimer = Timer(
      const Duration(milliseconds: 600),
      () => c.saveNote(ex.id, v),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sets = [for (var i = 0; i < ex.sets; i++) c.setData(ex, i)];
    final allDone = sets.every((s) => s.done);
    final hasPR = sets.any((s) => s.isPR);
    final status = hasPR ? C.accent : C.green;
    final timerActive = restLeft != null;
    final timerDone = restLeft == 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: _cardBox(timerActive && !timerDone ? C.accent : C.border),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            label: ex.name,
            excludeSemantics: true,
            onTap: () => setState(() => open = !open),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => open = !open),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                child: Row(
                  children: [
                    _statusBox(status, allDone || hasPR),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        ex.name,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (timerActive)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: (timerDone ? C.green : C.accent).withValues(
                            alpha: 0.13,
                          ),
                          border: Border.all(
                            color: timerDone ? C.green : C.accent,
                          ),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          timerDone
                              ? '▶ GO'
                              : '${restLeft! ~/ 60}:${(restLeft! % 60).toString().padLeft(2, '0')}',
                          style: mono(
                            11,
                            color: timerDone ? C.green : C.accent,
                            weight: FontWeight.w700,
                          ),
                        ),
                      )
                    else
                      Text(
                        '${ex.sets}×${ex.reps} @ ${fmtNum(ex.weight)}${ex.unit}',
                        style: mono(10, color: C.dim),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (open)
            Container(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: C.border)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const SizedBox(width: 20),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'REPS\nplan: ${ex.reps}',
                          textAlign: TextAlign.center,
                          style: mono(9, color: C.dim),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'WEIGHT\nplan: ${fmtNum(ex.weight)}${ex.unit}',
                          textAlign: TextAlign.center,
                          style: mono(9, color: C.dim),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  for (var si = 0; si < ex.sets; si++)
                    SetRow(
                      key: ValueKey('${ex.id}_$si'),
                      exercise: ex,
                      setIndex: si,
                      controller: c,
                      dow: widget.dow,
                      onDone: startRest,
                    ),
                  Semantics(
                    label: 'Notes for ${ex.name}',
                    child: TextField(
                      controller: note,
                      minLines: 2,
                      maxLines: 4,
                      onChanged: _noteChanged,
                      style: mono(11),
                      decoration: compactField(
                        hint: 'Notes (e.g. felt strong, form cue, next time try...)',
                        border: C.border,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class SetRow extends StatefulWidget {
  const SetRow({
    super.key,
    required this.exercise,
    required this.setIndex,
    required this.controller,
    required this.dow,
    required this.onDone,
  });

  final Exercise exercise;
  final int setIndex;
  final DayController controller;
  final int dow;
  final VoidCallback onDone;

  @override
  State<SetRow> createState() => _SetRowState();
}

class _SetRowState extends State<SetRow> {
  late final reps = TextEditingController(text: _data.reps.toString());
  late final weight = TextEditingController(text: fmtNum(_data.weight));

  Exercise get ex => widget.exercise;
  DayController get c => widget.controller;
  SetData get _data => c.setData(ex, widget.setIndex);

  @override
  void dispose() {
    reps.dispose();
    weight.dispose();
    super.dispose();
  }

  // An empty or zero entry falls back to the plan, like the web app.
  int get _reps {
    final v = int.tryParse(reps.text);
    return (v == null || v == 0) ? ex.reps : v;
  }

  double get _weight {
    final v = double.tryParse(weight.text);
    return (v == null || v == 0) ? ex.weight : v;
  }

  void _save() {
    if (_reps != _data.reps || _weight != _data.weight) {
      c.updateSet(widget.dow, ex, widget.setIndex, _reps, _weight);
    }
  }

  Future<void> _confirm() async {
    final done = await c.toggleSetDone(
      widget.dow,
      ex,
      widget.setIndex,
      _reps,
      _weight,
    );
    if (done) widget.onDone();
  }

  Widget _field(
    TextEditingController ctl,
    TextInputFormatter fmt,
    bool pr,
    TextInputType type,
    String label,
  ) => Expanded(
    child: Focus(
      onFocusChange: (f) => f ? null : _save(),
      child: Semantics(
        label: label,
        child: TextField(
          controller: ctl,
          textAlign: TextAlign.center,
          keyboardType: type,
          inputFormatters: [fmt],
          style: mono(12, color: pr ? C.accent : C.text),
          decoration: compactField(border: pr ? C.accent : C.border2),
          onSubmitted: (_) => _save(),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final n = widget.setIndex + 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 20,
                child: Text(
                  '$n',
                  textAlign: TextAlign.center,
                  style: mono(10, color: C.dim),
                ),
              ),
              const SizedBox(width: 6),
              _field(
                reps,
                repsFormatter,
                d.reps > ex.reps,
                TextInputType.number,
                'Reps set $n',
              ),
              const SizedBox(width: 6),
              _field(
                weight,
                weightFormatter,
                d.weight > ex.weight,
                const TextInputType.numberWithOptions(decimal: true),
                'Weight set $n',
              ),
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _confirm,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 6),
                minimumSize: const Size(0, 30),
                backgroundColor: d.done ? C.green : const Color(0x08FFFFFF),
                foregroundColor: d.done ? Colors.black : C.text,
                side: BorderSide(color: d.done ? C.green : C.border2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              child: Text(
                d.done ? '✓ SET $n DONE' : 'CONFIRM SET $n',
                style: mono(
                  10,
                  weight: d.done ? FontWeight.w600 : FontWeight.w400,
                  color: d.done ? Colors.black : C.text,
                  spacing: 0.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CardioCard extends StatefulWidget {
  const CardioCard({
    super.key,
    required this.cardio,
    required this.controller,
    required this.dow,
  });

  final Cardio cardio;
  final DayController controller;
  final int dow;

  @override
  State<CardioCard> createState() => _CardioCardState();
}

class _CardioCardState extends State<CardioCard> {
  bool open = false;
  late final value = TextEditingController(
    text: fmtNum(widget.controller.cardioData(widget.cardio).actual),
  );

  Cardio get cardio => widget.cardio;
  DayController get c => widget.controller;

  @override
  void dispose() {
    value.dispose();
    super.dispose();
  }

  double get _actual {
    final v = double.tryParse(value.text);
    return (v == null || v == 0) ? cardio.defaultVal : v;
  }

  @override
  Widget build(BuildContext context) {
    final data = c.cardioData(cardio);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: _cardBox(C.border),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => open = !open),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(
                children: [
                  _statusBox(C.green, data.done),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      cardio.name,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Text(
                    'Target: ${cardio.target}',
                    style: mono(10, color: C.dim),
                  ),
                ],
              ),
            ),
          ),
          if (open)
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: C.border)),
              ),
              child: Row(
                children: [
                  Text(
                    'Actual ${cardio.unit}:',
                    style: const TextStyle(fontSize: 11, color: C.dim2),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 90,
                    child: Focus(
                      onFocusChange: (f) => f
                          ? null
                          : c.updateCardio(widget.dow, cardio, _actual),
                      child: TextField(
                        controller: value,
                        textAlign: TextAlign.center,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [distanceFormatter],
                        style: mono(12),
                        decoration: compactField(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () =>
                        c.toggleCardioDone(widget.dow, cardio, _actual),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: data.done ? C.green : null,
                      foregroundColor: data.done ? Colors.black : C.dim,
                      side: BorderSide(color: data.done ? C.green : C.border2),
                    ),
                    child: Text(data.done ? '✓ DONE' : 'DONE', style: mono(10)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
