/// A rectangular integer grid. Cell IDs run left to right, then top to bottom.
class IntBoard extends Iterable<int> {
  IntBoard(this.rows, this.columns)
    : cells = List.generate(rows, (_) => List.filled(columns, 0));
  final int rows, columns;
  final List<List<int>> cells;
  @override
  int get length => rows * columns;
  int operator [](int cell) => cells[cell ~/ columns][cell % columns];
  void operator []=(int cell, int value) =>
      cells[cell ~/ columns][cell % columns] = value;
  @override
  Iterator<int> get iterator => cells.expand((row) => row).iterator;
  void restore(List<int> values) {
    if (values.length != length) {
      throw ArgumentError('Board dimensions do not match.');
    }
    for (int row = 0; row < rows; row++) {
      cells[row].setRange(0, columns, values, row * columns);
    }
  }

  void clear() {
    for (final row in cells) {
      row.fillRange(0, columns, 0);
    }
  }
}
