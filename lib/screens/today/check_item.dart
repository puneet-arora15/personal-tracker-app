import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/schedule.dart';

class CheckItem extends StatelessWidget {
  const CheckItem({
    super.key,
    required this.item,
    required this.state,
    required this.isPast,
    required this.onToggle,
  });

  final Item item;
  final CheckState? state;
  final bool isPast;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final done = state?.done ?? false;
    final pastDue = isPast && !done && !item.readonly;
    final water = item.type == 'water';
    final tick = water ? C.blue : C.green;

    final bg = done
        ? tick.withValues(alpha: 0.08)
        : pastDue
        ? C.amber.withValues(alpha: 0.07)
        : C.card;
    final border = done
        ? tick.withValues(alpha: 0.3)
        : pastDue
        ? C.amber.withValues(alpha: 0.35)
        : C.border;
    final labelColor = done
        ? C.dim
        : pastDue
        ? C.amber
        : C.text;

    return Semantics(
      label: item.label,
      checked: item.readonly ? null : done,
      enabled: !item.readonly,
      onTap: item.readonly ? null : onToggle,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: item.readonly ? null : onToggle,
        behavior: HitTestBehavior.opaque,
        child: Container(
          margin: const EdgeInsets.only(bottom: 3),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(color: border),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: done ? tick : Colors.transparent,
                  border: Border.all(
                    color: done
                        ? tick
                        : pastDue
                        ? C.amber
                        : C.border2,
                    width: 1.5,
                  ),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: done
                    ? const Icon(Icons.check, size: 11, color: Colors.black)
                    : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.label,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: labelColor,
                    decoration: done ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              if (item.macro != null)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(item.macro!, style: mono(9, color: C.dim)),
                ),
              if (done && (state?.timestamp ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(state!.timestamp, style: mono(9, color: C.green)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
