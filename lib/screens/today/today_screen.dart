import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import 'day_view.dart';

/// Week strip + the selected day.
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.state});
  final AppState state;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  int weekOffset = 0;
  late int selectedDow = dateToDow(DateTime.now());
  Set<int> badminton = {};
  String? _loadedWeek;

  AppState get state => widget.state;

  DateTime get weekStart =>
      addDays(weekStartOf(DateTime.now()), weekOffset * 7);

  /// Which days of this week have badminton booked (shown as 🏸).
  Future<void> _loadWeek() async {
    final api = state.api;
    final ws = toDateStr(weekStart);
    if (api == null || _loadedWeek == ws) return;
    _loadedWeek = ws;
    try {
      final r = await api.get('/week-config', query: {'weekStart': ws});
      final days = {
        for (final d in (r['badmintonDays'] as List))
          (d is num ? d : d['dow'] as num).toInt(),
      };
      if (mounted && _loadedWeek == ws) setState(() => badminton = days);
    } catch (_) {
      if (mounted) setState(() => badminton = {});
    }
  }

  void _goWeek(int delta) => setState(() {
    weekOffset += delta;
    selectedDow = 0;
    badminton = {};
  });

  @override
  Widget build(BuildContext context) {
    final api = state.api;
    if (api == null) {
      return const Center(child: Text('Add your API key in Settings.'));
    }
    _loadWeek();

    final today = dateOnly(DateTime.now());
    final ws = weekStart;
    final selected = addDays(ws, selectedDow);
    final last = addDays(ws, 6);
    final month = ws.month == last.month
        ? '${monthLabels[ws.month - 1]} ${ws.year}'
        : '${monthLabels[ws.month - 1]} – ${monthLabels[last.month - 1]} ${last.year}';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Previous week',
                    onPressed: () => _goWeek(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text(month, style: mono(11, color: C.dim, spacing: 1)),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Next week',
                    onPressed: () => _goWeek(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                  const Spacer(),
                  if (weekOffset != 0)
                    TextButton(
                      onPressed: () => setState(() {
                        weekOffset = 0;
                        selectedDow = dateToDow(today);
                        badminton = {};
                      }),
                      child: Text(
                        'TODAY',
                        style: mono(9, color: C.accent, spacing: 1),
                      ),
                    ),
                ],
              ),
              Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    _DayChip(
                      label: dayLabels[i],
                      date: addDays(ws, i),
                      selected: i == selectedDow,
                      isToday: addDays(ws, i) == today,
                      badminton: badminton.contains(i),
                      onTap: () => setState(() => selectedDow = i),
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
        Expanded(
          child: DayView(
            key: ValueKey('${state.baseUrl}|${toDateStr(selected)}'),
            api: api,
            plans: state.plans,
            date: toDateStr(selected),
            dow: selectedDow,
            isToday: selected == today,
          ),
        ),
      ],
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.label,
    required this.date,
    required this.selected,
    required this.isToday,
    required this.badminton,
    required this.onTap,
  });

  final String label;
  final DateTime date;
  final bool selected;
  final bool isToday;
  final bool badminton;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      button: true,
      selected: selected,
      label: '$label ${date.day}',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? C.accent
                : badminton
                ? C.accent.withValues(alpha: 0.03)
                : Colors.transparent,
            border: Border.all(
              color: selected
                  ? C.accent
                  : isToday
                  ? C.accent.withValues(alpha: 0.27)
                  : C.border,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: [
              Text(
                label,
                style: mono(
                  9,
                  color: selected
                      ? Colors.black
                      : isToday
                      ? C.accent
                      : C.dim,
                  spacing: 1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${date.day}',
                style: mono(
                  13,
                  color: selected ? Colors.black : C.text,
                  weight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 3),
              SizedBox(
                height: 11,
                child: Text(
                  badminton ? '🏸' : '',
                  style: const TextStyle(fontSize: 9),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
