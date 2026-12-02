enum PieceColor {
  white,
  black;

  PieceColor get opponent =>
      this == PieceColor.white ? PieceColor.black : PieceColor.white;

  String get label => this == PieceColor.white ? 'White' : 'Black';
}

enum PieceType {
  pawn(value: 100, symbol: ''),
  knight(value: 320, symbol: 'N'),
  bishop(value: 330, symbol: 'B'),
  rook(value: 500, symbol: 'R'),
  queen(value: 900, symbol: 'Q'),
  king(value: 20000, symbol: 'K');

  final int value;
  final String symbol;

  const PieceType({required this.value, required this.symbol});
}

class ChessPiece {
  final PieceColor color;
  final PieceType type;

  const ChessPiece({required this.color, required this.type});

  @override
  bool operator ==(Object other) =>
      other is ChessPiece && other.color == color && other.type == type;

  @override
  int get hashCode => Object.hash(color, type);
}

class BoardPos {
  final int row; // 0 = rank 8 (top), 7 = rank 1 (bottom)
  final int col; // 0 = file a (left), 7 = file h (right)

  const BoardPos(this.row, this.col);

  bool get isValid => row >= 0 && row < 8 && col >= 0 && col < 8;

  String get algebraic {
    const files = 'abcdefgh';
    return '${files[col]}${8 - row}';
  }

  @override
  bool operator ==(Object other) =>
      other is BoardPos && other.row == row && other.col == col;

  @override
  int get hashCode => row * 8 + col;

  @override
  String toString() => algebraic;
}

class ChessMove {
  final BoardPos from;
  final BoardPos to;
  final PieceType? promotion;
  final bool isEnPassant;
  final bool isCastleKingSide;
  final bool isCastleQueenSide;
  final ChessPiece? capturedPiece;

  const ChessMove({
    required this.from,
    required this.to,
    this.promotion,
    this.isEnPassant = false,
    this.isCastleKingSide = false,
    this.isCastleQueenSide = false,
    this.capturedPiece,
  });

  @override
  bool operator ==(Object other) =>
      other is ChessMove &&
      other.from == from &&
      other.to == to &&
      other.promotion == promotion;

  @override
  int get hashCode => Object.hash(from, to, promotion);
}

enum ChessGameStatus {
  playing,
  check,
  checkmate,
  stalemate,
  drawInsufficientMaterial,
  drawFiftyMove,
  drawThreefold;

  bool get isGameOver =>
      this != ChessGameStatus.playing && this != ChessGameStatus.check;
}

class CastlingRights {
  bool whiteKingSide;
  bool whiteQueenSide;
  bool blackKingSide;
  bool blackQueenSide;

  CastlingRights({
    this.whiteKingSide = true,
    this.whiteQueenSide = true,
    this.blackKingSide = true,
    this.blackQueenSide = true,
  });

  CastlingRights copy() => CastlingRights(
        whiteKingSide: whiteKingSide,
        whiteQueenSide: whiteQueenSide,
        blackKingSide: blackKingSide,
        blackQueenSide: blackQueenSide,
      );

  String encode() =>
      '${whiteKingSide ? 'K' : ''}'
      '${whiteQueenSide ? 'Q' : ''}'
      '${blackKingSide ? 'k' : ''}'
      '${blackQueenSide ? 'q' : ''}';
}

class ChessSnapshot {
  final List<List<ChessPiece?>> board;
  final PieceColor turn;
  final CastlingRights castling;
  final BoardPos? enPassantTarget;
  final int halfMoveClock;
  final int fullMoveNumber;
  final ChessMove? lastMove;
  final List<ChessPiece> capturedWhite;
  final List<ChessPiece> capturedBlack;
  final String positionKey;

  ChessSnapshot({
    required this.board,
    required this.turn,
    required this.castling,
    required this.enPassantTarget,
    required this.halfMoveClock,
    required this.fullMoveNumber,
    required this.lastMove,
    required this.capturedWhite,
    required this.capturedBlack,
    required this.positionKey,
  });
}

