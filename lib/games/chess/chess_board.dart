import 'package:flutter/material.dart';

import 'chess_models.dart';
import 'chess_piece_painter.dart';

class ChessBoard extends StatelessWidget {
  final List<List<ChessPiece?>> board;
  final double boardSize;
  final BoardPos? selectedSquare;
  final List<ChessMove> legalMovesFromSelected;
  final ChessMove? lastMove;
  final BoardPos? checkedKingPos;
  final ChessMove? hintMove;
  final bool flipped;
  final void Function(BoardPos pos) onSquareTap;

  const ChessBoard({
    super.key,
    required this.board,
    required this.boardSize,
    required this.selectedSquare,
    required this.legalMovesFromSelected,
    required this.lastMove,
    required this.checkedKingPos,
    this.hintMove,
    required this.flipped,
    required this.onSquareTap,
  });

  static const Color _lightSquare = Color(0xFFF0D9B5);
  static const Color _darkSquare = Color(0xFFB58863);
  static const Color _frameColor = Color(0xFF4A3321);
  static const Color _lastMoveColor = Color(0xAAACA23A);
  static const Color _selectedColor = Color(0xAA6A994E);
  static const Color _hintColor = Color(0x6600B4D8);
  static const Color _hintBorderColor = Color(0xFF0096C7);

  @override
  Widget build(BuildContext context) {
    const double borderWidth = 6.0;
    final innerSize = boardSize - borderWidth * 2;
    final squareSize = innerSize / 8;

    final legalTargetMap = <BoardPos, ChessMove>{
      for (final m in legalMovesFromSelected) m.to: m,
    };

    return Container(
      width: boardSize,
      height: boardSize,
      padding: const EdgeInsets.all(borderWidth),
      decoration: BoxDecoration(
        color: _frameColor,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Column(
          children: List.generate(8, (visualRow) {
            final row = flipped ? 7 - visualRow : visualRow;
            return Row(
              children: List.generate(8, (visualCol) {
                final col = flipped ? 7 - visualCol : visualCol;
                final pos = BoardPos(row, col);
                final isLight = (row + col).isEven;
                final piece = board[row][col];
                final isSelected = selectedSquare == pos;
                final isLastMove =
                    lastMove?.from == pos || lastMove?.to == pos;
                final isHint =
                    hintMove?.from == pos || hintMove?.to == pos;
                final isCheckedKing = checkedKingPos == pos;
                final legalMove = legalTargetMap[pos];

                return _ChessSquare(
                  key: ValueKey('chess_sq_${pos.algebraic}'),
                  pos: pos,
                  size: squareSize,
                  baseColor: isLight ? _lightSquare : _darkSquare,
                  labelColor: isLight ? _darkSquare : _lightSquare,
                  showRankLabel: visualCol == 0,
                  showFileLabel: visualRow == 7,
                  piece: piece,
                  isSelected: isSelected,
                  isLastMove: isLastMove,
                  isHint: isHint,
                  isCheckedKing: isCheckedKing,
                  legalMove: legalMove,
                  onTap: () => onSquareTap(pos),
                );
              }),
            );
          }),
        ),
      ),
    );
  }
}

class _ChessSquare extends StatelessWidget {
  final BoardPos pos;
  final double size;
  final Color baseColor;
  final Color labelColor;
  final bool showRankLabel;
  final bool showFileLabel;
  final ChessPiece? piece;
  final bool isSelected;
  final bool isLastMove;
  final bool isHint;
  final bool isCheckedKing;
  final ChessMove? legalMove;
  final VoidCallback onTap;

  const _ChessSquare({
    super.key,
    required this.pos,
    required this.size,
    required this.baseColor,
    required this.labelColor,
    required this.showRankLabel,
    required this.showFileLabel,
    required this.piece,
    required this.isSelected,
    required this.isLastMove,
    required this.isHint,
    required this.isCheckedKing,
    required this.legalMove,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isCaptureTarget =
        legalMove != null && (piece != null || legalMove!.isEnPassant);
    final coordFontSize = (size * 0.22).clamp(8.0, 12.0);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          children: [
            // Base square & highlight tint
            Positioned.fill(
              child: ColoredBox(
                color: baseColor,
                child: isHint
                    ? Container(
                        decoration: BoxDecoration(
                          color: ChessBoard._hintColor,
                          border: Border.all(
                            color: ChessBoard._hintBorderColor,
                            width: (size * 0.08).clamp(2.0, 3.5),
                          ),
                        ),
                      )
                    : isSelected
                        ? const ColoredBox(color: ChessBoard._selectedColor)
                        : isLastMove
                            ? const ColoredBox(color: ChessBoard._lastMoveColor)
                            : null,
              ),
            ),
            // Check warning glow behind king
            if (isCheckedKing)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        Colors.red.shade600.withValues(alpha: 0.9),
                        Colors.red.shade700.withValues(alpha: 0.0),
                      ],
                      radius: 0.6,
                    ),
                  ),
                ),
              ),
            // Rank coordinate (left edge)
            if (showRankLabel)
              Positioned(
                top: 2,
                left: 3,
                child: Text(
                  '${8 - pos.row}',
                  style: TextStyle(
                    fontSize: coordFontSize,
                    fontWeight: FontWeight.bold,
                    color: labelColor,
                    height: 1,
                  ),
                ),
              ),
            // File coordinate (bottom edge)
            if (showFileLabel)
              Positioned(
                bottom: 2,
                right: 3,
                child: Text(
                  'abcdefgh'[pos.col],
                  style: TextStyle(
                    fontSize: coordFontSize,
                    fontWeight: FontWeight.bold,
                    color: labelColor,
                    height: 1,
                  ),
                ),
              ),
            // Piece rendering
            if (piece != null)
              Center(
                child: ChessPieceWidget(
                  piece: piece!,
                  size: size * 0.86,
                ),
              ),
            // Legal move hint
            if (legalMove != null)
              Center(
                child: isCaptureTarget
                    ? Container(
                        width: size * 0.88,
                        height: size * 0.88,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.black.withValues(alpha: 0.28),
                            width: (size * 0.09).clamp(2.5, 5.0),
                          ),
                        ),
                      )
                    : Container(
                        width: size * 0.30,
                        height: size * 0.30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black.withValues(alpha: 0.24),
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

