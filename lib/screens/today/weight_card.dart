import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/input_formatters.dart';
import '../../core/theme.dart';
import '../../state/day_controller.dart';

/// Optional daily weigh-in: type a number, then leave the box (or press done) to save.
class WeightCard extends StatefulWidget {
  const WeightCard({super.key, required this.controller});
  final DayController controller;

  @override
  State<WeightCard> createState() => _WeightCardState();
}

class _WeightCardState extends State<WeightCard> {
  late final text = TextEditingController(text: _fmt(widget.controller.weight));
  bool saved = false;
  Timer? _savedTimer;

  DayController get c => widget.controller;

  static String _fmt(double? w) =>
      w == null ? '' : w.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');

  @override
  void dispose() {
    _savedTimer?.cancel();
    text.dispose();
    super.dispose();
  }

  Future<void> commit() async {
    final raw = text.text.trim();
    if (raw.isEmpty) {
      if (c.weight != null) await c.saveWeight(null);
      return;
    }
    final kg = double.tryParse(raw);
    if (kg == null || kg <= 0 || kg >= 300) {
      text.text = _fmt(c.weight); // invalid → snap back
      return;
    }
    final rounded = (kg * 10).round() / 10;
    text.text = _fmt(rounded);
    if (rounded != c.weight) {
      await c.saveWeight(rounded);
      if (!mounted) return;
      setState(() => saved = true);
      _savedTimer = Timer(
        const Duration(milliseconds: 1500),
        () => mounted ? setState(() => saved = false) : null,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final avg = c.avg7;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: C.border)),
      ),
      child: Row(
        children: [
          const Text('⚖️'),
          const SizedBox(width: 8),
          Text('WEIGHT', style: mono(10, color: C.dim, spacing: 0.5)),
          const SizedBox(width: 10),
          SizedBox(
            width: 76,
            child: Focus(
              onFocusChange: (f) => f ? null : commit(),
              child: Semantics(
                label: 'Weight in kg',
                child: TextField(
                  controller: text,
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    bodyWeightFormatter,
                    LengthLimitingTextInputFormatter(5),
                  ],
                  style: mono(13),
                  decoration: compactField(hint: '—'),
                  onSubmitted: (_) => commit(),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text('kg', style: mono(11, color: C.dim)),
          const Spacer(),
          if (saved)
            Text('saved ✓', style: mono(10, color: C.green))
          else if (avg != null)
            Text(
              '7d avg ${avg.toStringAsFixed(1)} kg',
              style: mono(10, color: C.dim),
            ),
        ],
      ),
    );
  }
}
