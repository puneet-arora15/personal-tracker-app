import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api.dart';
import '../../core/dates.dart';
import '../../core/theme.dart';

class LogEntry {
  LogEntry(Map<String, dynamic> j)
    : date = j['date'] as String,
      dow = j['dow'] as int,
      label = j['label'] as String,
      type = j['type'] as String,
      timestamp = j['timestamp'] as String;

  final String date;
  final int dow;
  final String label;
  final String type; // meal | task | supp | gym | pr | water
  final String timestamp;

  bool get isGym => type == 'gym' || type == 'pr';
}

/// The week's activity log, with a copy button for pasting into Claude.
class LogScreen extends StatefulWidget {
  const LogScreen({super.key, required this.api});
  final ApiClient api;

  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  int weekOffset = 0;
  String tab = 'ALL';
  late Future<List<LogEntry>> future = _load();

  DateTime get weekStart =>
      addDays(weekStartOf(DateTime.now()), weekOffset * 7);

  Future<List<LogEntry>> _load() async {
    final rows = await widget.api.get(
      '/log',
      query: {'weekStart': toDateStr(weekStart)},
    ) as List;
    return [for (final r in rows) LogEntry(r)]; // newest first
  }

  void _go(int delta) => setState(() {
    weekOffset += delta;
    future = _load();
  });

  bool _show(LogEntry e) => switch (tab) {
    'GYM' => e.isGym,
    'OTHER' => !e.isGym,
    _ => true,
  };

  static const _colors = {
    'meal': C.green,
    'water': C.blue,
    'task': C.accent,
    'supp': C.amber,
    'gym': C.purple,
    'pr': C.accent,
  };

  Future<void> _copy(List<LogEntry> entries) async {
    // Oldest first reads best when pasted into a review.
    final text = entries.reversed
        .map(
          (e) =>
              '${e.timestamp} | ${dayLabels[e.dow]} | ${e.type} | ${e.label}',
        )
        .join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Copied ${entries.length} entries')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ws = weekStart;
    final we = addDays(ws, 6);
    return Scaffold(
      appBar: AppBar(title: const Text('Activity log'), backgroundColor: C.bg),
      body: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous week',
                onPressed: () => _go(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Text(
                '${ws.day} ${monthLabels[ws.month - 1]} – ${we.day} ${monthLabels[we.month - 1]}',
                style: mono(11, color: C.dim2),
              ),
              IconButton(
                tooltip: 'Next week',
                onPressed: weekOffset >= 0 ? null : () => _go(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (final t in const ['ALL', 'GYM', 'OTHER'])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(t, style: mono(10)),
                      selected: tab == t,
                      onSelected: (_) => setState(() => tab = t),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<LogEntry>>(
              future: future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return Center(child: Text('Could not load: ${snap.error}'));
                }
                final entries = snap.data!.where(_show).toList();
                return Column(
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: TextButton.icon(
                          onPressed: entries.isEmpty
                              ? null
                              : () => _copy(entries),
                          icon: const Icon(Icons.copy, size: 14),
                          label: Text('COPY ALL', style: mono(10, spacing: 1)),
                        ),
                      ),
                    ),
                    Expanded(
                      child: entries.isEmpty
                          ? Center(
                              child: Text(
                                'NO ENTRIES YET',
                                style: mono(12, color: C.dim, spacing: 1),
                              ),
                            )
                          : RefreshIndicator(
                              onRefresh: () async {
                                setState(() => future = _load());
                                await future;
                              },
                              child: ListView.separated(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                itemCount: entries.length,
                                separatorBuilder: (_, _) =>
                                    const Divider(height: 1),
                                itemBuilder: (_, i) {
                                  final e = entries[i];
                                  final color = _colors[e.type] ?? C.accent;
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 7,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SizedBox(
                                          width: 92,
                                          child: Text(
                                            e.timestamp,
                                            style: mono(10, color: C.dim),
                                          ),
                                        ),
                                        SizedBox(
                                          width: 28,
                                          child: Text(
                                            dayLabels[e.dow].substring(0, 3),
                                            style: const TextStyle(
                                              fontSize: 10,
                                              color: C.dim2,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: Text(
                                            e.label,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              height: 1.4,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          margin: const EdgeInsets.only(
                                            left: 6,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: color.withValues(alpha: 0.1),
                                            border: Border.all(
                                              color: color.withValues(
                                                alpha: 0.25,
                                              ),
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: Text(
                                            e.type,
                                            style: mono(9, color: color),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
