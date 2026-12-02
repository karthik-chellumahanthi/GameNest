import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../controllers/sudoku_controller.dart';
import '../../../core/theme/app_theme.dart';

/// Sudoku cell widget
class SudokuCellWidget extends StatefulWidget {
  final int row;
  final int col;
  final int value;
  final int initialValue;
  final bool isSelected;
  final VoidCallback onTap;
  final ValueChanged<int> onValueChanged;

  const SudokuCellWidget({
    super.key,
    required this.row,
    required this.col,
    required this.value,
    required this.initialValue,
    required this.isSelected,
    required this.onTap,
    required this.onValueChanged,
  });

  @override
  State<SudokuCellWidget> createState() => _SudokuCellWidgetState();
}

class _SudokuCellWidgetState extends State<SudokuCellWidget> {
  @override
  Widget build(BuildContext context) {
    final controller = context.read<SudokuController>();
    final isInitial = widget.initialValue != 0;

    return GestureDetector(
      onTap: () {
        widget.onTap();
        controller.selectCell(widget.row, widget.col);
      },
      child: Container(
        decoration: BoxDecoration(
          border: _getBorder(),
          color: _getCellColor(isInitial),
        ),
        child: Center(
          child: Text(
            widget.value == 0 ? '' : widget.value.toString(),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: _getTextColor(controller, widget.row, widget.col),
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
    final top = (widget.row % 3 == 0)
        ? _getBorderSide(thick: true)
        : _getBorderSide();
    final bottom = (widget.row % 3 == 2)
        ? _getBorderSide(thick: true)
        : _getBorderSide();
    final left = (widget.col % 3 == 0)
        ? _getBorderSide(thick: true)
        : _getBorderSide();
    final right = (widget.col % 3 == 2)
        ? _getBorderSide(thick: true)
        : _getBorderSide();

    return Border(top: top, bottom: bottom, left: left, right: right);
  }

  Color _getCellColor(bool isInitial) {
    if (widget.isSelected) {
      return AppTheme.primaryColor.withValues(alpha: 0.3);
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
class SudokuGridWidget extends StatefulWidget {
  const SudokuGridWidget({super.key});

  @override
  State<SudokuGridWidget> createState() => _SudokuGridWidgetState();
}

class _SudokuGridWidgetState extends State<SudokuGridWidget> {
  int? selectedRow;
  int? selectedCol;

  @override
  Widget build(BuildContext context) {
    return Consumer<SudokuController>(
      builder: (context, controller, _) {
        return Container(
          padding: EdgeInsets.all(16),
          child: AspectRatio(
            aspectRatio: 1.0,
            child: Column(
              children: List.generate(9, (row) {
                return Expanded(
                  child: Row(
                    children: List.generate(9, (col) {
                      return Expanded(
                        child: SudokuCellWidget(
                          row: row,
                          col: col,
                          value: controller.getCellValue(row, col),
                          initialValue: controller.getInitialValue(row, col),
                          isSelected: selectedRow == row && selectedCol == col,
                          onTap: () {
                            setState(() {
                              if (selectedRow == row && selectedCol == col) {
                                selectedRow = null;
                                selectedCol = null;
                              } else {
                                selectedRow = row;
                                selectedCol = col;
                              }
                            });
                          },
                          onValueChanged: (value) {
                            controller.setCellValue(row, col, value);
                          },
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
          padding: EdgeInsets.all(16),
          child: Column(
            children: [
              // Hint mode instruction and error messages
              if (controller.hintMode || controller.hintError != null)
                Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
              // First row: Numbers 1-5
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(5, (index) {
                  final number = index + 1;
                  final isSelected = controller.selectedNumber == number;
                  return ElevatedButton(
                    onPressed: () => controller.selectNumber(number),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isSelected
                          ? Colors.deepPurple
                          : AppTheme.primaryColor,
                      padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                    child: Text(
                      number.toString(),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  );
                }),
              ),
              SizedBox(height: 8),
              // Second row: Numbers 6-9 + Delete button
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ...List.generate(4, (index) {
                    final number = index + 6;
                    final isSelected = controller.selectedNumber == number;
                    return ElevatedButton(
                      onPressed: () => controller.selectNumber(number),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isSelected
                            ? Colors.deepPurple
                            : AppTheme.primaryColor,
                        padding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      child: Text(
                        number.toString(),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    );
                  }),
                  ElevatedButton(
                    onPressed: () => controller.clearSelectedCell(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange,
                      padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                    child: Text(
                      'Del',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12),
              // Control buttons row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => controller.toggleHintMode(),
                    icon: Icon(Icons.lightbulb),
                    label: Text('Hint'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: controller.hintMode
                          ? Colors.amber
                          : Colors.blue,
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () =>
                        _showRestartConfirmation(context, controller),
                    icon: Icon(Icons.restart_alt),
                    label: Text('Restart'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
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

  /// Show restart confirmation dialog
  void _showRestartConfirmation(
    BuildContext context,
    SudokuController controller,
  ) {
    showDialog(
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
