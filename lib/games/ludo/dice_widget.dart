// dice_widget.dart
//
// A self-contained animated die. It owns its own "rolling" spin animation
// but the actual random *value* always comes from the controller (so game
// logic and visuals never disagree) — call [DiceWidgetController.spinTo]
// with the authoritative result once you have it.

import 'dart:math';
import '../../core/utils/game_delay.dart';
import 'package:flutter/material.dart';

/// Lets the parent trigger a spin-to-value animation on demand.
class DiceWidgetController {
  _DiceWidgetState? _state;

  void _attach(_DiceWidgetState state) => _state = state;

  Future<void> spinTo(int value) async {
    await _state?._spinTo(value);
  }

  /// Resets the displayed die back to 1 and stops any ongoing animation.
  void reset() {
    _state?._reset();
  }
}

class DiceWidget extends StatefulWidget {
  const DiceWidget({
    super.key,
    required this.controller,
    required this.color,
    required this.enabled,
    required this.onTap,
    this.size = 64,
    this.initialValue = 1,
  });

  final DiceWidgetController controller;
  final Color color;
  final bool enabled;
  final VoidCallback onTap;
  final double size;
  final int initialValue;

  @override
  State<DiceWidget> createState() => _DiceWidgetState();
}

class _DiceWidgetState extends State<DiceWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  final _flicker = GameDelay();
  int _displayValue = 1;
  final _rand = Random();

  @override
  void initState() {
    super.initState();
    widget.controller._attach(this);
    _displayValue = widget.initialValue;
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) {
      _flicker.resume();
    } else {
      _flicker.pause();
    }
  }

  @override
  void dispose() {
    _flicker.cancel();
    _anim.dispose();
    super.dispose();
  }

  void _reset() {
    if (!mounted) return;
    _flicker.cancel();
    _anim.reset();
    setState(() => _displayValue = 1);
  }

  Future<void> _spinTo(int finalValue) async {
    // Quick flicker through random faces, then settle on the real value.
    const flickerSteps = 6;
    for (var i = 0; i < flickerSteps; i++) {
      if (!mounted) return;
      setState(() => _displayValue = 1 + _rand.nextInt(6));
      if (!await _flicker.wait(const Duration(milliseconds: 55))) return;
    }
    if (!mounted) return;
    setState(() => _displayValue = finalValue);
    await _anim.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.enabled ? widget.onTap : null,
      child: AnimatedBuilder(
        animation: _anim,
        builder: (context, child) {
          final bounce = sin(_anim.value * pi) * 8;
          final rotation = _anim.value * 2 * pi * 0.5;
          return Transform.translate(
            offset: Offset(0, -bounce),
            child: Transform.rotate(angle: rotation, child: child),
          );
        },
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(widget.size * 0.2),
            border: Border.all(
              color: widget.enabled ? widget.color : Colors.grey.shade400,
              width: 3,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: CustomPaint(
            painter: _DiePipsPainter(
              value: _displayValue,
              color: widget.enabled ? Colors.black87 : Colors.grey,
            ),
          ),
        ),
      ),
    );
  }
}

class _DiePipsPainter extends CustomPainter {
  _DiePipsPainter({required this.value, required this.color});
  final int value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final r = size.width * 0.08;
    final positions = _pipPositions(value, size);
    for (final p in positions) {
      canvas.drawCircle(p, r, paint);
    }
  }

  List<Offset> _pipPositions(int v, Size s) {
    final left = s.width * 0.25;
    final mid = s.width * 0.5;
    final right = s.width * 0.75;
    final top = s.height * 0.25;
    final centerY = s.height * 0.5;
    final bottom = s.height * 0.75;

    switch (v) {
      case 1:
        return [Offset(mid, centerY)];
      case 2:
        return [Offset(left, top), Offset(right, bottom)];
      case 3:
        return [Offset(left, top), Offset(mid, centerY), Offset(right, bottom)];
      case 4:
        return [
          Offset(left, top),
          Offset(right, top),
          Offset(left, bottom),
          Offset(right, bottom),
        ];
      case 5:
        return [
          Offset(left, top),
          Offset(right, top),
          Offset(mid, centerY),
          Offset(left, bottom),
          Offset(right, bottom),
        ];
      case 6:
      default:
        return [
          Offset(left, top),
          Offset(right, top),
          Offset(left, centerY),
          Offset(right, centerY),
          Offset(left, bottom),
          Offset(right, bottom),
        ];
    }
  }

  @override
  bool shouldRepaint(covariant _DiePipsPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.color != color;
}
