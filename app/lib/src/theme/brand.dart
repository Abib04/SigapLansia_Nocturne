import 'package:flutter/material.dart';

/// Horizontal artwork fits a toolbar. The stacked artwork has room on launch.
class SigapBrand extends StatelessWidget {
  const SigapBrand({super.key}) : stacked = false;
  const SigapBrand.stacked({super.key}) : stacked = true;

  final bool stacked;

  @override
  Widget build(BuildContext context) {
    if (stacked) {
      return Image.asset(
        'assets/care/splash.webp',
        semanticLabel: 'SigapLansia',
        width: 192,
        height: 176,
        fit: BoxFit.contain,
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/care/mark.webp',
          width: 32,
          height: 32,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'SigapLansia',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: Theme.of(context).colorScheme.secondary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
