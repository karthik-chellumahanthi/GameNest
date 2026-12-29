import 'package:game_nest/core/widgets/gameplay_banner_space.dart';
import 'package:flutter/material.dart';
import '../../../core/utils/dialog_helper.dart';
import 'package:provider/provider.dart';
import '../controllers/sudoku_controller.dart';
import '../../../core/theme/app_theme.dart';

/// Sudoku cell widget
class SudokuCellWidget extends StatelessWidget {
  final int row;
  final int col;
  final int value;
  final Set<int> marks;
  final bool isIncorrect;
  final int initialValue;
  final bool isSelected;
  final bool inSelectedLine;
  final bool matchesDigit;
  final bool markConflict;
  final VoidCallback onTap;

  const SudokuCellWidget({
    super.key,
    required this.row,
    required this.col,
    required this.value,
    this.marks = const {},
    this.isIncorrect = false,
    required this.initialValue,
    required this.isSelected,
    this.inSelectedLine = false,
    this.matchesDigit = false,
    this.markConflict = false,
    required this.onTap,
  });

  static const _ink = Color(0xFF1055B5);
  static const _minor = BorderSide(color: Color(0xFF8695A7), width: 0.5);
  static const _major = BorderSide(color: Color(0xFF1D2D42), width: 1.8);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(color: _getCellColor()),
        // Draw each shared edge once. Foreground borders keep the text and
        // pencil slots centered even beside a thicker 3 × 3 divider.
        foregroundDecoration: BoxDecoration(
          border: Border(
            top: row % 3 == 0 ? _major : _minor,
            left: col % 3 == 0 ? _major : _minor,
            bottom: row == 8 ? _major : BorderSide.none,
            right: col == 8 ? _major : BorderSide.none,
          ),
        ),
        child: value == 0
            ? _pencilMarks()
            : FractionallySizedBox(
                // Keep the same digit-to-cell proportion across board sizes.
                widthFactor: .82,
                heightFactor: .82,
                child: FittedBox(
                  child: Text(
                    '$value',
                    style: TextStyle(
                      fontSize: 30,
                      height: 1.1,
                      fontWeight: FontWeight.normal,
                      color: initialValue != 0
                          ? Colors.black
                          : isIncorrect
                          ? Colors.red
                          : _ink,
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget? _pencilMarks() {
    if (marks.isEmpty) return null;
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final digit in marks)
          FractionallySizedBox(
            widthFactor: 1 / 3,
            heightFactor: 1 / 3,
            alignment: Alignment((digit - 1) % 3 - 1.0, (digit - 1) ~/ 3 - 1.0),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$digit',
                semanticsLabel: 'Marked $digit',
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.1,
                  fontWeight: FontWeight.w600,
                  color: _ink,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Color _getCellColor() {
    if (markConflict) return const Color(0xFFFFCDD2);
    if (isSelected) return const Color(0xFFB5DCFF);
    if (matchesDigit) return const Color(0xFFD6EBFF);
    if (inSelectedLine) return const Color(0xFFEEF6FF);
    return Colors.white;
  }
}

/// Sudoku grid widget
class SudokuGridWidget extends StatelessWidget {
  const SudokuGridWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<SudokuController>(
      builder: (context, controller, _) {
        final selected = controller.gameOver || controller.hintMode
            ? null
            : controller.selectedCell;
        final digit = selected?.visibleDigit ?? 0;
        return Container(
          padding: EdgeInsets.all(16),
          child: AspectRatio(
            aspectRatio: 1.0,
            child: Column(
              children: List.generate(9, (row) {
                return Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: List.generate(9, (col) {
                      final cell = controller.board.getCell(row, col);
                      return Expanded(
                        child: SudokuCellWidget(
                          row: row,
                          col: col,
                          value: cell.userValue,
                          marks: cell.marks,
                          isIncorrect:
                              cell.userValue != 0 &&
                              !cell.isCorrect(
                                controller.board.solution[row][col],
                              ),
                          initialValue: cell.initialValue,
                          isSelected: cell == selected,
                          inSelectedLine:
                              selected?.row == row || selected?.col == col,
                          matchesDigit: digit != 0 && cell.showsDigit(digit),
                          markConflict: controller.hasMarkConflict(cell),
                          onTap: () => controller.selectCell(row, col),
                        ),
                      );
                    }),
                  ),
                );
              }),
            ),
          ),
        );
      },
    );
  }
}

/// Number pad for Sudoku
class SudokuNumberPad extends StatelessWidget {
  const SudokuNumberPad({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<SudokuController>(
      builder: (context, controller, _) {
        final remaining = controller.board.remainingByDigit;
        final blocked = controller.blockedDigits;
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            children: [
              // A hint uses a cell tap, so use the keypad's existing space for
              // its instructions. The board and action row stay in place.
              Stack(
                alignment: Alignment.center,
                children: [
                  Visibility(
                    visible: !controller.hintMode,
                    maintainSize: true,
                    maintainState: true,
                    maintainAnimation: true,
                    child: Column(
                      children: [
                        for (var row = 0; row < 2; row++)
                          Row(
                            children: [
                              for (var col = 0; col < 5; col++)
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.all(2),
                                    child: _key(
                                      controller,
                                      row * 5 + col + 1,
                                      remaining,
                                      blocked,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  if (controller.hintMode)
                    Positioned.fill(
                      child: LayoutBuilder(
                        builder: (context, bounds) => FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Container(
                            width: bounds.maxWidth,
                            padding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: controller.hintError != null
                                  ? Colors.red[50]
                                  : Colors.amber[50],
                              border: Border.all(
                                color: controller.hintError != null
                                    ? Colors.red
                                    : Colors.amber,
                                width: 1,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              controller.hintError ??
                                  'Select an empty cell to reveal the answer',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: controller.hintError != null
                                    ? Colors.red[700]
                                    : Colors.amber[900],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _requestHint(context, controller),
                      icon: controller.hintMode
                          ? null
                          : const Icon(Icons.lightbulb, size: 18),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          controller.hintMode ? 'Cancel hint' : 'Hint',
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        fixedSize: const Size.fromHeight(48),
                        foregroundColor: controller.hintMode
                            ? Colors.black87
                            : Colors.white,
                        backgroundColor: controller.hintMode
                            ? Colors.amber
                            : Colors.blue.shade700,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Semantics(
                      toggled: controller.markMode,
                      child: ElevatedButton.icon(
                        onPressed: controller.hintMode
                            ? null
                            : controller.toggleMarkMode,
                        icon: Icon(
                          controller.markMode
                              ? Icons.check
                              : Icons.edit_outlined,
                          size: 18,
                        ),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Mark'),
                        ),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          fixedSize: const Size.fromHeight(48),
                          foregroundColor: controller.markMode
                              ? Colors.white
                              : Colors.deepPurple.shade800,
                          backgroundColor: controller.markMode
                              ? AppTheme.primaryColor
                              : Colors.deepPurple.shade50,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () =>
                          _showRestartConfirmation(context, controller),
                      icon: const Icon(Icons.restart_alt, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Restart'),
                      ),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        fixedSize: const Size.fromHeight(48),
                        backgroundColor: Colors.red.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _requestHint(
    BuildContext context,
    SudokuController controller,
  ) async {
    if (controller.hintMode) {
      controller.toggleHintMode();
      return;
    }
    final board = controller.board;
    controller.stopTimer();
    final accepted = await DialogHelper.showRewardPrompt(
      context,
      gameId: 'sudoku',
      reason: 'hint',
      message: 'Watch an ad to reveal the answer in one empty square.',
    );
    if (!context.mounted || controller.board != board || controller.gameOver) {
      return;
    }
    controller.startTimer();
    if (accepted) controller.toggleHintMode();
  }

  Widget _key(
    SudokuController controller,
    int number,
    List<int> remaining,
    Set<int> blocked,
  ) {
    final delete = number == 10;
    final completed = !delete && remaining[number] == 0;
    final ruledOut = blocked.contains(number);
    final disabled = completed || ruledOut;
    final selected = !disabled && controller.selectedNumber == number;
    final button = ElevatedButton(
      key: ValueKey('sudoku-key-$number'),
      onPressed: disabled
          ? null
          : delete
          ? controller.clearSelectedCell
          : () => controller.selectNumber(number),
      style: ElevatedButton.styleFrom(
        foregroundColor: delete ? Colors.white : const Color(0xFF073965),
        disabledBackgroundColor: const Color(0xFFE4E8ED),
        disabledForegroundColor: const Color(0xFF606B78),
        fixedSize: const Size.fromHeight(40),
        padding: const EdgeInsets.symmetric(vertical: 3),
        side: selected
            ? const BorderSide(color: Color(0xFF1055B5), width: 2)
            : null,
        backgroundColor: delete
            ? Colors.orange
            : selected
            ? const Color(0xFF83CFFF)
            : const Color(0xFFB9E5FF),
      ),
      child: delete
          ? const Icon(Icons.backspace_outlined, semanticLabel: 'Delete')
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$number',
                    semanticsLabel: completed
                        ? '$number, complete'
                        : ruledOut
                        ? '$number, unavailable here, ${remaining[number]} remaining'
                        : '$number, ${remaining[number]} remaining',
                    style: const TextStyle(
                      fontSize: 18,
                      height: 1.1,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  ExcludeSemantics(
                    child: Text(
                      '${remaining[number]}',
                      style: const TextStyle(
                        fontSize: 11,
                        height: 1.1,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
    if (!controller.markMode || !ruledOut || completed) return button;
    // Keep the disabled button's semantics and the existing red conflict flash.
    return GestureDetector(
      excludeFromSemantics: true,
      behavior: HitTestBehavior.opaque,
      onTap: () => controller.explainBlockedMark(number),
      child: button,
    );
  }

  /// Show restart confirmation dialog
  void _showRestartConfirmation(
    BuildContext context,
    SudokuController controller,
  ) {
    showGameplayDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('Restart Level?'),
          content: Text(
            'Are you sure you want to restart this level? Your progress will be lost.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                controller.restartLevel();
                Navigator.pop(context);
              },
              child: Text('Restart', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
  }
}
