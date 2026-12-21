import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tube_sort/tube_sort.dart';

/// Keep one row of full-size tap targets. Widths are based on the action,
/// including its alternate labels, so toggling a tool doesn't move its peers.
class ArcadeControls extends StatelessWidget {
  const ArcadeControls({super.key, required this.actions});

  final Map<String, VoidCallback?> actions;

  static const _gap = 6.0;
  static const _target = kMinInteractiveDimension;

  static double _width(String label) => switch (label) {
    'Undo (1)' || TubeSort.rewardedUndoLabel => 164,
    '+1 Tube' || 'Added' => 102,
    'Reset' => 94,
    'Preview' || 'Hide preview' || 'Flag mode' || 'Flag mode ✓' => 138,
    _ => 110,
  };

  @override
  Widget build(BuildContext context) {
    final gaps = _gap * (actions.length - 1);
    final minimum = _target * actions.length + gaps;
    final preferred = actions.keys.fold<double>(
      gaps,
      (sum, key) => sum + _width(key),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.clamp(minimum, preferred);
        final fraction = (width - minimum) / (preferred - minimum);
        final row = Row(
          mainAxisSize: MainAxisSize.min,
          spacing: _gap,
          children: [
            for (final action in actions.entries)
              SizedBox(
                width: _target + (_width(action.key) - _target) * fraction,
                height: _target,
                child: _Control(label: action.key, onPressed: action.value),
              ),
          ],
        );
        // Only split-screen widths smaller than the tap targets need to scroll.
        return constraints.maxWidth < minimum
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: row,
              )
            : Center(child: row);
      },
    );
  }
}

class _Control extends StatelessWidget {
  const _Control({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  static const style = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size.zero),
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6)),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final undo = label.startsWith('Undo');
    final tonal = undo || label == 'Hint';
    final icon = switch (label) {
      'Previous' => Icons.chevron_left,
      'Next level' => Icons.chevron_right,
      'Undo' || 'Undo (1)' || TubeSort.rewardedUndoLabel => Icons.undo,
      'Hint' => Icons.lightbulb_outline,
      'Restart' || 'Reset' => Icons.refresh,
      'New deal' => Icons.shuffle,
      'Auto' => Icons.auto_awesome,
      'Added' => Icons.check,
      _ => null,
    };
    final content = LayoutBuilder(
      builder: (context, bounds) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final room = bounds.maxWidth / math.max(1.0, scale);
        final paid = label == TubeSort.rewardedUndoLabel;
        // Keep the price choice visible even when there isn't room for words.
        if (paid && room < 116) {
          return const FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                Text('Undo'),
                Icon(Icons.ondemand_video, size: 16),
                Icon(Icons.monetization_on_outlined, size: 16),
              ],
            ),
          );
        }
        if (icon != null && room < 56 && label != 'Undo (1)') {
          return Icon(icon, size: 22);
        }
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              if (icon != null &&
                  !paid &&
                  (tonal || label == 'Added') &&
                  room >= 70)
                Icon(icon, size: 18),
              Text(label, maxLines: 1, softWrap: false),
            ],
          ),
        );
      },
    );
    return Tooltip(
      message: label,
      child: tonal
          ? FilledButton.tonal(
              onPressed: onPressed,
              style: style,
              child: content,
            )
          : OutlinedButton(onPressed: onPressed, style: style, child: content),
    );
  }
}
