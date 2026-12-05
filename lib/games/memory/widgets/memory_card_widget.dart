import 'package:flutter/material.dart';
import '../models/memory_models.dart';

/// Memory Card Widget
/// Animated card that can be flipped
class MemoryCardWidget extends StatefulWidget {
  final MemoryCard card;
  final VoidCallback onTap;
  final bool canFlip;

  const MemoryCardWidget({
    super.key,
    required this.card,
    required this.onTap,
    required this.canFlip,
  });

  @override
  State<MemoryCardWidget> createState() => _MemoryCardWidgetState();
}

class _MemoryCardWidgetState extends State<MemoryCardWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );

    _animation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );

    // Trigger animation when card flips
    if (widget.card.isFlipped || widget.card.isMatched) {
      _animationController.forward();
    }
  }

  @override
  void didUpdateWidget(MemoryCardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Handle flip animation
    final faceUp = widget.card.isFlipped || widget.card.isMatched;
    if (faceUp && !_animationController.isForwardOrCompleted) {
      _animationController.forward();
    } else if (!faceUp && _animationController.isForwardOrCompleted) {
      _animationController.reverse();
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.canFlip && !widget.card.isMatched ? widget.onTap : null,
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, child) {
          // Calculate the rotation angle (180 degrees = pi radians)
          final angle = _animation.value * 3.14159265359;

          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.001)
              ..rotateY(angle),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: _getCardColor(),
                border: Border.all(color: Colors.deepPurple, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()..rotateY(angle),
                child: _getCardContent(),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Get card background color based on state
  Color _getCardColor() {
    if (widget.card.isMatched) {
      return Colors.green.withValues(alpha: 0.3);
    }
    if (widget.card.isFlipped) {
      return Colors.white;
    }
    return Colors.deepPurple;
  }

  /// Get card content (emoji or back)
  Widget _getCardContent() {
    if (widget.card.isFlipped || widget.card.isMatched) {
      return Center(
        child: Text(widget.card.emoji, style: const TextStyle(fontSize: 48)),
      );
    } else {
      return const Center(
        child: Icon(Icons.help_outline, size: 40, color: Colors.white),
      );
    }
  }
}
