import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/gym.dart';
import '../../models/schedule.dart';
import '../../state/day_controller.dart';
import 'check_item.dart';
import 'gym_section.dart';

({Color color, String icon}) _tagStyle(String t) => switch (t) {
  'supp' => (color: C.amber, icon: '💊'),
  'water' => (color: C.blue, icon: '💧'),
  'prep' => (color: C.purple, icon: '📦'),
  _ => (color: C.accent, icon: '⏰'),
};

class SlotCard extends StatelessWidget {
  const SlotCard({
    super.key,
    required this.block,
    required this.controller,
    required this.plans,
    required this.dow,
    required this.isNow,
    required this.isPast,
  });

  final Block block;
  final DayController controller;
  final Map<String, GymPlan> plans;
  final int dow;
  final bool isNow;
  final bool isPast;

  @override
  Widget build(BuildContext context) {
    final plan = block.isGym ? plans[block.gymKey] : null;
    return Opacity(
      opacity: block.isBookend ? 0.45 : 1,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: C.border)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 88,
              child: Padding(
                padding: const EdgeInsets.only(top: 2, right: 6),
                child: Text(
                  block.label,
                  style: mono(
                    10,
                    color: isNow ? C.accent : C.dim,
                  ).copyWith(height: 1.5),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      '${block.emoji} ${block.title}'.trim(),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (block.note.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        block.note,
                        style: const TextStyle(
                          fontSize: 11,
                          color: C.dim2,
                          height: 1.5,
                        ),
                      ),
                    ),
                  if (plan != null)
                    GymSection(plan: plan, controller: controller, dow: dow)
                  else
                    for (final item in block.items)
                      CheckItem(
                        key: ValueKey(item.id),
                        item: item,
                        state: controller.checks[item.id],
                        isPast: isPast,
                        onToggle: () => controller.toggleCheck(dow, item),
                      ),
                  if (block.tags.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final tg in block.tags)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: _tagStyle(tg.t).color
                                    .withValues(alpha: 0.07),
                                border: Border.all(
                                  color: _tagStyle(tg.t).color
                                      .withValues(alpha: 0.15),
                                ),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '${_tagStyle(tg.t).icon} ${tg.tx}',
                                style: mono(10, color: _tagStyle(tg.t).color),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
