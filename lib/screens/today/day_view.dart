import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../models/gym.dart';
import '../../state/day_controller.dart';
import '../../state/day_progress.dart';
import 'slot_card.dart';
import 'weight_card.dart';

// Which weekdays carry the meal-prep / grocery badges (Wed, Sun).
const _mealPrepDows = {2, 6};

class DayView extends StatefulWidget {
  const DayView({
    super.key,
    required this.api,
    required this.plans,
    required this.date,
    required this.dow,
    required this.isToday,
  });

  final ApiClient api;
  final Map<String, GymPlan> plans;
  final String date;
  final int dow;
  final bool isToday;

  @override
  State<DayView> createState() => _DayViewState();
}

class _DayViewState extends State<DayView> {
  late final DayController c = DayController(widget.api, widget.date);
  final nowKey = GlobalKey();
  Timer? _clock;
  int nowMinutes = _minutesNow();
  bool _scrolled = false;

  static int _minutesNow() {
    final n = DateTime.now();
    return n.hour * 60 + n.minute;
  }

  @override
  void initState() {
    super.initState();
    c.onError = (m) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(m)));
    };
    c.addListener(_scrollToNowOnce);
    c.load();
    if (widget.isToday) {
      _clock = Timer.periodic(
        const Duration(minutes: 1),
        (_) => setState(() => nowMinutes = _minutesNow()),
      );
    }
  }

  void _scrollToNowOnce() {
    if (_scrolled || c.loading || !widget.isToday) return;
    _scrolled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToNow());
  }

  void _scrollToNow() {
    final ctx = nowKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 300),
        alignment: 0.3,
      );
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      if (c.loading && c.blocks.isEmpty) {
        return const Center(child: CircularProgressIndicator());
      }
      if (c.loadError != null) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Could not load: ${c.loadError}',
                  textAlign: TextAlign.center,
                ),
              ),
              FilledButton(onPressed: c.load, child: const Text('Retry')),
            ],
          ),
        );
      }
      final p = dayProgress(c.blocks, widget.plans, c.checks, c.gym);
      final nowIdx = widget.isToday ? nowIndex(c.blocks, nowMinutes) : -1;
      final badge = c.blocks
          .where((b) => b.title.startsWith('Badminton') && !b.isBookend)
          .firstOrNull;

      return Stack(
        children: [
          RefreshIndicator(
            onRefresh: c.load,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 90),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LinearProgressIndicator(
                    value: p.percent / 100,
                    minHeight: 2,
                    backgroundColor: const Color(0xFF1A1A1A),
                    color: C.accent,
                  ),
                  _StatsRow(p: p),
                  WeightCard(key: ValueKey(widget.date), controller: c),
                  _DayBar(
                    dow: widget.dow,
                    badminton: badge != null,
                    mealPrep: _mealPrepDows.contains(widget.dow),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      children: [
                        for (var i = 0; i < c.blocks.length; i++)
                          Column(
                            key: i == nowIdx ? nowKey : null,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (i == nowIdx)
                                _NowBanner(label: c.blocks[i].label),
                              SlotCard(
                                block: c.blocks[i],
                                controller: c,
                                plans: widget.plans,
                                dow: widget.dow,
                                isNow: i == nowIdx,
                                isPast:
                                    widget.isToday &&
                                    !c.blocks[i].isBookend &&
                                    i < nowIdx &&
                                    nowIdx < c.blocks.length - 1,
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (widget.isToday)
            Positioned(
              right: 20,
              bottom: 20,
              child: FilledButton.icon(
                onPressed: _scrollToNow,
                icon: const Icon(Icons.circle, size: 8),
                label: Text(
                  'NOW',
                  style: mono(
                    10,
                    weight: FontWeight.w700,
                    color: Colors.black,
                    spacing: 1,
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.p});
  final DayProgress p;

  @override
  Widget build(BuildContext context) {
    final water = p.waterMl >= 1000
        ? '${(p.waterMl / 1000).toStringAsFixed(1)}L'
        : '${p.waterMl}ml';
    final tiles = [
      (p.done.toString(), C.accent, 'DONE'),
      (p.total.toString(), C.text, 'TASKS'),
      (water, C.blue, 'WATER'),
      ('${p.percent}%', C.green, 'DAY'),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: C.border)),
      ),
      child: Row(
        children: [
          for (final (v, color, label) in tiles)
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: C.card,
                  border: Border.all(color: C.border),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Column(
                  children: [
                    Text(
                      v,
                      style: mono(14, color: color, weight: FontWeight.w500),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 9,
                        color: C.dim,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DayBar extends StatelessWidget {
  const _DayBar({
    required this.dow,
    required this.badminton,
    required this.mealPrep,
  });
  final int dow;
  final bool badminton;
  final bool mealPrep;

  Widget _badge(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.07),
      border: Border.all(color: color.withValues(alpha: 0.2)),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(text, style: mono(9, color: color, spacing: 1)),
  );

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: C.border)),
    ),
    child: Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          dayNames[dow].toUpperCase(),
          style: mono(11, color: C.dim2, spacing: 1),
        ),
        badminton
            ? _badge('BADMINTON 🏸', C.accent)
            : _badge('REGULAR', C.green),
        if (mealPrep) _badge('MEAL PREP', C.amber),
        if (mealPrep) _badge('GROCERY', C.purple),
      ],
    ),
  );
}

class _NowBanner extends StatelessWidget {
  const _NowBanner({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 2),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    decoration: BoxDecoration(
      color: C.accent.withValues(alpha: 0.03),
      border: Border.symmetric(
        horizontal: BorderSide(color: C.accent.withValues(alpha: 0.1)),
      ),
    ),
    child: Row(
      children: [
        const Icon(Icons.circle, size: 6, color: C.accent),
        const SizedBox(width: 8),
        Text('NOW — $label', style: mono(10, color: C.accent, spacing: 1)),
      ],
    ),
  );
}
