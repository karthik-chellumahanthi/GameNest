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
  final int mark;
  final int initialValue;
  final bool isSelected;
  final bool inSelectedLine;
  final bool matchesDigit;
  final VoidCallback onTap;

  const SudokuCellWidget({
    super.key,
    required this.row,
    required this.col,
    required this.value,
    this.mark = 0,
    required this.initialValue,
    required this.isSelected,
    this.inSelectedLine = false,
    this.matchesDigit = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final controller = context.read<SudokuController>();
    final isInitial = initialValue != 0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          border: _getBorder(),
          color: _getCellColor(isInitial),
        ),
        child: value == 0 && mark != 0
            ? Padding(
                padding: const EdgeInsets.only(top: 1, right: 2),
                child: FractionallySizedBox(
                  alignment: Alignment.topRight,
                  widthFactor: .5,
                  heightFactor: .6,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topRight,
                    child: Text(
                      '$mark',
                      semanticsLabel: 'Marked $mark',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.1,
                        fontWeight: FontWeight.w600,
                        color: Colors.teal.shade800,
                      ),
                    ),
                  ),
                ),
              )
            : Center(
                child: Text(
                  value == 0 ? '' : value.toString(),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: _getTextColor(controller, row, col),
                  ),
                ),
              ),
      ),
    );
  }

  BorderSide _getBorderSide({bool thick = false}) {
    return BorderSide(color: Colors.black, width: thick ? 2.0 : 1.0);
  }

  Border _getBorder() {
    final top = (row % 3 == 0) ? _getBorderSide(thick: true) : _getBorderSide();
    final bottom = (row % 3 == 2)
        ? _getBorderSide(thick: true)
        : _getBorderSide();
    final left = (col % 3 == 0)
        ? _getBorderSide(thick: true)
        : _getBorderSide();
    final right = (col % 3 == 2)
        ? _getBorderSide(thick: true)
        : _getBorderSide();

    return Border(top: top, bottom: bottom, left: left, right: right);
  }

  Color _getCellColor(bool isInitial) {
    if (isSelected) {
      return AppTheme.primaryColor.withValues(alpha: 0.3);
    }
    // Keep fixed clues slightly darker. A matching digit takes priority
    // over the row and column tint, including when an entry is incorrect.
    if (matchesDigit) {
      return isInitial ? const Color(0xFFBEDCF7) : const Color(0xFFD6EBFF);
    }
    if (inSelectedLine) {
      return isInitial ? const Color(0xFFD6CEEA) : const Color(0xFFF0EBFC);
    }
    return isInitial ? Colors.grey[300]! : Colors.white;
  }

  Color _getTextColor(SudokuController controller, int row, int col) {
    final userValue = controller.getCellValue(row, col);
    final solutionValue = controller.board.solution[row][col];

    if (userValue == 0) {
      return Colors.black;
    }

    if (userValue == solutionValue) {
      return AppTheme.primaryColor;
    } else {
      return Colors.red;
    }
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
                          mark: cell.mark,
                          initialValue: cell.initialValue,
                          isSelected: cell == selected,
                          inSelectedLine:
                              selected?.row == row || selected?.col == col,
                          matchesDigit:
                              digit != 0 && cell.visibleDigit == digit,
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
                                    child: _key(controller, row * 5 + col + 1),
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

  Widget _key(SudokuController controller, int number) {
    final delete = number == 10;
    return ElevatedButton(
      onPressed: delete
          ? controller.clearSelectedCell
          : () => controller.selectNumber(number),
      style: ElevatedButton.styleFrom(
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 10),
        backgroundColor: delete
            ? Colors.orange
            : controller.selectedNumber == number
            ? Colors.deepPurple
            : AppTheme.primaryColor,
      ),
      child: delete
          ? const Icon(Icons.backspace_outlined, semanticLabel: 'Delete')
          : Text('$number'),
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
