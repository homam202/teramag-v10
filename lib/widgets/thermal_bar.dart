import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

/// Tall vertical thermal bar (Grey -> Gold -> Red). [fraction] 0..1, with scale ticks (top -> bottom).
class ThermalBar extends StatelessWidget {
  final double fraction;
  final List<String> ticks;
  const ThermalBar({super.key, required this.fraction, required this.ticks});
  @override
  Widget build(BuildContext context) {
    final t = fraction.clamp(0.0, 1.0).toDouble();
    return LayoutBuilder(builder: (_, c) {
      final h = c.maxHeight.isFinite ? c.maxHeight : 300.0;
      return SizedBox(
        height: h,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 76,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(38),
              border: Border.all(color: Colors.white24, width: 2),
              gradient: const LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [TM.grey, TM.gold, TM.hot],
              ),
            ),
            child: Stack(children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 120),
                top: 0, left: 0, right: 0,
                height: h * (1 - t),
                child: Container(
                  decoration: BoxDecoration(
                    color: TM.navy.withOpacity(0.86),
                    borderRadius: BorderRadius.circular(38),
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final l in ticks) Text(l, style: const TextStyle(fontSize: 11, color: TM.grey))],
          ),
        ]),
      );
    });
  }
}
