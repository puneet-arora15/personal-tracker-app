import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../state/app_state.dart';

typedef Json = Map<String, dynamic>;

/// Progress over a chosen range, from the server's /api/stats.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, required this.state});
  final AppState state;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  static const ranges = {'7D': 7, '14D': 14, '30D': 30, '90D': 90, 'ALL': 3650};
  int days = 14;
  Future<Json>? future;

  void _load() {
    final api = widget.state.api;
    if (api == null) return;
    future = api.get('/stats', query: {'days': '$days'}).then((r) => r as Json);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.state.api == null) {
      return const Center(child: Text('Add your API key in Settings.'));
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final e in ranges.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    label: Text(e.key, style: mono(10)),
                    selected: days == e.value,
                    onSelected: (_) => setState(() {
                      days = e.value;
                      _load();
                    }),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<Json>(
            future: future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) {
                return Center(child: Text('Could not load: ${snap.error}'));
              }
              return RefreshIndicator(
                onRefresh: () async {
                  setState(_load);
                  await future;
                },
                child: _StatsBody(data: snap.data!),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _StatsBody extends StatelessWidget {
  const _StatsBody({required this.data});
  final Json data;

  @override
  Widget build(BuildContext context) {
    final w = data['workouts'] as Json,
        s = data['strength'] as Json,
        c = data['consistency'] as Json;
    final h = data['water'] as Json, wt = data['weight'] as Json;
    final series = [
      for (final p in wt['series'] as List) (p['weight'] as num).toDouble(),
    ];
    final change = wt['change'] as num?;
    final latest = wt['latest'] as Json?;
    final start = wt['start'] as Json?;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        _Section('MOMENTUM', [
          _Tiles([
            (w['thisWeek'].toString(), 'THIS WEEK'),
            (w['lastWeek'].toString(), 'LAST WEEK'),
            ('${w['streak']}d', 'STREAK'),
            (
              w['daysSinceLast'] == null ? '—' : '${w['daysSinceLast']}d',
              'SINCE LAST',
            ),
          ]),
          _Bars('WORKOUTS PER WEEK', [
            for (final b in w['byWeek'] as List)
              (_wk(b['weekStart']), (b['count'] as num).toDouble()),
          ]),
        ]),
        _Section('STRENGTH', [
          _Tiles([('${s['totalSets']}', 'SETS'), ('${s['prs']}', 'PRs')]),
          _Bars('VOLUME PER WEEK (KG)', [
            for (final b in s['volumeByWeek'] as List)
              (_wk(b['weekStart']), (b['volume'] as num).toDouble()),
          ]),
          if ((s['recentPRs'] as List).isNotEmpty) const _Label('RECENT PRs'),
          for (final p in s['recentPRs'] as List)
            _Row(
              '🏆 ${p['exercise']}',
              '${p['reps']} × ${_n(p['weight'])}${p['unit']}  ·  ${p['date']}',
            ),
          if ((s['exercises'] as List).isNotEmpty) const _Label('EXERCISES'),
          for (final e in s['exercises'] as List)
            _Row(
              '${e['name']}',
              '${_n(e['currentWeight'])}kg × ${e['currentReps']}  ·  max ${_n(e['maxWeight'])}  ·  ${e['sessions']}×',
            ),
        ]),
        _Section('CONSISTENCY', [
          _Tiles([
            ('${c['total']}', 'TICKS'),
            ('${c['avgPerDay']}', 'PER DAY'),
            ('${c['activeDays']}', 'ACTIVE DAYS'),
          ]),
          _Bars('TICKS BY WEEKDAY', [
            for (final d in c['byWeekday'] as List)
              (
                const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][d['dow'] as int],
                (d['count'] as num).toDouble(),
              ),
          ]),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in (c['byType'] as Json).entries)
                Chip(
                  label: Text('${e.key} ${e.value}', style: mono(10)),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ]),
        _Section('HYDRATION', [
          _Tiles([
            ('${h['avgCount']}', 'AVG CUPS'),
            ('${h['daysHitTarget']}/${h['daysLogged']}', 'DAYS ON TARGET'),
            ('${h['bestStreak']}d', 'BEST STREAK'),
          ]),
        ]),
        _Section('WEIGHT', [
          if (latest == null)
            const Text('No weigh-ins yet.', style: TextStyle(color: C.dim))
          else ...[
            _Tiles([
              ((_n(latest['weight'])), 'LATEST KG'),
              (start == null ? '—' : _n(start['weight']), 'START KG'),
              (
                change == null ? '—' : '${change > 0 ? '+' : ''}${_n(change)}',
                'CHANGE KG',
              ),
            ]),
            if (series.length >= 2)
              SizedBox(
                height: 70,
                child: CustomPaint(
                  painter: _Sparkline(series),
                  size: Size.infinite,
                ),
              ),
          ],
        ]),
      ],
    );
  }

  static String _wk(String weekStart) => weekStart.substring(5); // MM-DD
  static String _n(Object? v) =>
      (v as num).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: mono(10, color: C.accent, spacing: 2)),
        const SizedBox(height: 8),
        ...[
          for (final c in children)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: c),
        ],
      ],
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Text(text, style: mono(9, color: C.dim, spacing: 1.5));
}

class _Tiles extends StatelessWidget {
  const _Tiles(this.tiles);
  final List<(String, String)> tiles;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (v, l) in tiles)
        Expanded(
          child: Container(
            margin: const EdgeInsets.only(right: 6),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(
              color: C.card,
              border: Border.all(color: C.border),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Column(
              children: [
                Text(v, style: mono(16, weight: FontWeight.w500)),
                const SizedBox(height: 3),
                Text(
                  l,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 8.5,
                    color: C.dim,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _Row extends StatelessWidget {
  const _Row(this.left, this.right);
  final String left;
  final String right;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 6),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: C.border)),
    ),
    child: Row(
      children: [
        Expanded(child: Text(left, style: const TextStyle(fontSize: 12))),
        Text(right, style: mono(10, color: C.dim2)),
      ],
    ),
  );
}

class _Bars extends StatelessWidget {
  const _Bars(this.title, this.points);
  final String title;
  final List<(String, double)> points;

  @override
  Widget build(BuildContext context) {
    final maxV = points.fold<double>(0, (m, p) => p.$2 > m ? p.$2 : m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(title),
        const SizedBox(height: 6),
        SizedBox(
          height: 70,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (label, v) in points)
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionallySizedBox(
                            heightFactor: maxV == 0
                                ? 0.02
                                : (v / maxV).clamp(0.02, 1.0),
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              decoration: BoxDecoration(
                                color: v == 0 ? C.border : C.accent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(label, style: mono(8, color: C.dim, spacing: 0)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Sparkline extends CustomPainter {
  _Sparkline(this.values);
  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    final lo = values.reduce((a, b) => a < b ? a : b),
        hi = values.reduce((a, b) => a > b ? a : b);
    final span = (hi - lo) == 0 ? 1 : hi - lo;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height - (values[i] - lo) / span * (size.height - 8) - 4;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = C.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_Sparkline old) => old.values != values;
}
