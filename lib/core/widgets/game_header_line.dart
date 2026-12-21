import 'package:flutter/material.dart';

/// Reserves a line at the user's text size even if a wider score or message
/// needs to scale down. Only the content scales, never the board or tap area.
class GameHeaderLine extends StatelessWidget {
  const GameHeaderLine({
    super.key,
    required this.child,
    this.paddingHeight = 0,
    this.minimumHeight = 0,
  });

  final Widget child;
  final double paddingHeight;
  final double minimumHeight;

  @override
  Widget build(BuildContext context) {
    final line = MediaQuery.textScalerOf(context).scale(14) * 20 / 14;
    return SizedBox(
      height: line.clamp(minimumHeight, double.infinity) + paddingHeight,
      child: FittedBox(fit: BoxFit.scaleDown, child: child),
    );
  }
}
