import 'package:flutter/material.dart';

import 'chess_models.dart';

class ChessPieceWidget extends StatelessWidget {
  final ChessPiece piece;
  final double size;

  const ChessPieceWidget({
    super.key,
    required this.piece,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _ChessPiecePainter(piece),
        ),
      ),
    );
  }
}

class _ChessPiecePainter extends CustomPainter {
  final ChessPiece piece;

  const _ChessPiecePainter(this.piece);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 100.0;
    canvas.save();
    canvas.scale(s, s);

    final isWhite = piece.color == PieceColor.white;
    final fillPaint = Paint()
      ..color = isWhite ? const Color(0xFFFFFCF5) : const Color(0xFF272220)
      ..style = PaintingStyle.fill;

    final outlinePaint = Paint()
      ..color = isWhite ? const Color(0xFF2B2118) : const Color(0xFF14110F)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final detailPaint = Paint()
      ..color = isWhite ? const Color(0xFF2B2118) : const Color(0xFFDCD0BE)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.22)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2);

    switch (piece.type) {
      case PieceType.pawn:
        _drawPawn(canvas, fillPaint, outlinePaint, detailPaint, shadowPaint);
      case PieceType.rook:
        _drawRook(canvas, fillPaint, outlinePaint, detailPaint, shadowPaint);
      case PieceType.knight:
        _drawKnight(canvas, fillPaint, outlinePaint, detailPaint, shadowPaint);
      case PieceType.bishop:
        _drawBishop(canvas, fillPaint, outlinePaint, detailPaint, shadowPaint);
      case PieceType.queen:
        _drawQueen(canvas, fillPaint, outlinePaint, detailPaint, shadowPaint);
      case PieceType.king:
        _drawKing(canvas, fillPaint, outlinePaint, detailPaint, shadowPaint);
    }

    canvas.restore();
  }

  void _paintSilhouette(
    Canvas canvas,
    Path path,
    Paint fill,
    Paint outline,
    Paint shadow,
  ) {
    canvas.save();
    canvas.translate(0, 2.2);
    canvas.drawPath(path, shadow);
    canvas.restore();
    canvas.drawPath(path, fill);
    canvas.drawPath(path, outline);
  }

  void _drawBasePedestal(Path p, double left, double right, double bottom) {
    p.moveTo(left, bottom);
    p.lineTo(right, bottom);
    p.lineTo(right, bottom - 7);
    p.lineTo(right - 5, bottom - 12);
    p.lineTo(left + 5, bottom - 12);
    p.lineTo(left, bottom - 7);
    p.close();
  }

  void _drawPawn(
    Canvas canvas,
    Paint fill,
    Paint outline,
    Paint detail,
    Paint shadow,
  ) {
    final body = Path()
      ..moveTo(27, 86)
      ..lineTo(73, 86)
      ..lineTo(73, 79)
      ..lineTo(66, 73)
      ..quadraticBezierTo(59, 60, 57, 47)
      ..lineTo(63, 43)
      ..lineTo(63, 39)
      ..lineTo(37, 39)
      ..lineTo(37, 43)
      ..lineTo(43, 47)
      ..quadraticBezierTo(41, 60, 34, 73)
      ..lineTo(27, 79)
      ..close();

    _paintSilhouette(canvas, body, fill, outline, shadow);

    // Head
    final head = Path()..addOval(Rect.fromCircle(center: const Offset(50, 27), radius: 12.5));
    _paintSilhouette(canvas, head, fill, outline, shadow);

    canvas.drawLine(const Offset(33, 75), const Offset(67, 75), detail);
  }

  void _drawRook(
    Canvas canvas,
    Paint fill,
    Paint outline,
    Paint detail,
    Paint shadow,
  ) {
    final path = Path()
      ..moveTo(23, 86)
      ..lineTo(77, 86)
      ..lineTo(77, 78)
      ..lineTo(70, 72)
      ..lineTo(66, 36)
      ..lineTo(73, 30)
      ..lineTo(73, 17)
      ..lineTo(64, 17)
      ..lineTo(64, 24)
      ..lineTo(55, 24)
      ..lineTo(55, 17)
      ..lineTo(45, 17)
      ..lineTo(45, 24)
      ..lineTo(36, 24)
      ..lineTo(36, 17)
      ..lineTo(27, 17)
      ..lineTo(27, 30)
      ..lineTo(34, 36)
      ..lineTo(30, 72)
      ..lineTo(23, 78)
      ..close();

    _paintSilhouette(canvas, path, fill, outline, shadow);
    canvas.drawLine(const Offset(34, 36), const Offset(66, 36), detail);
    canvas.drawLine(const Offset(30, 72), const Offset(70, 72), detail);
  }

  void _drawKnight(
    Canvas canvas,
    Paint fill,
    Paint outline,
    Paint detail,
    Paint shadow,
  ) {
    final base = Path();
    _drawBasePedestal(base, 23, 77, 86);

    final head = Path()
      ..moveTo(32, 74)
      ..quadraticBezierTo(31, 56, 40, 45)
      ..quadraticBezierTo(30, 48, 24, 44)
      ..lineTo(20, 38)
      ..quadraticBezierTo(24, 29, 36, 23)
      ..lineTo(40, 14)
      ..lineTo(49, 20)
      ..quadraticBezierTo(68, 22, 74, 43)
      ..quadraticBezierTo(77, 58, 70, 74)
      ..close();

    _paintSilhouette(canvas, head, fill, outline, shadow);
    _paintSilhouette(canvas, base, fill, outline, shadow);

    // Eye and mane accents
    canvas.drawCircle(const Offset(37, 31), 2.3, detail..style = PaintingStyle.fill);
    detail.style = PaintingStyle.stroke;
    canvas.drawArc(
      const Rect.fromLTWH(49, 27, 16, 34),
      -0.8,
      2.1,
      false,
      detail,
    );
  }

  void _drawBishop(
    Canvas canvas,
    Paint fill,
    Paint outline,
    Paint detail,
    Paint shadow,
  ) {
    final base = Path();
    _drawBasePedestal(base, 24, 76, 86);

    final body = Path()
      ..moveTo(31, 74)
      ..quadraticBezierTo(35, 58, 39, 48)
      ..quadraticBezierTo(32, 34, 50, 20)
      ..quadraticBezierTo(68, 34, 61, 48)
      ..quadraticBezierTo(65, 58, 69, 74)
      ..close();

    _paintSilhouette(canvas, body, fill, outline, shadow);
    _paintSilhouette(canvas, base, fill, outline, shadow);

    final finial = Path()..addOval(Rect.fromCircle(center: const Offset(50, 14.5), radius: 5));
    _paintSilhouette(canvas, finial, fill, outline, shadow);

    // Miter diagonal slit and collar
    canvas.drawLine(const Offset(45, 31), const Offset(55, 41), detail);
    canvas.drawLine(const Offset(39, 48), const Offset(61, 48), detail);
  }

  void _drawQueen(
    Canvas canvas,
    Paint fill,
    Paint outline,
    Paint detail,
    Paint shadow,
  ) {
    final base = Path();
    _drawBasePedestal(base, 22, 78, 86);

    final crown = Path()
      ..moveTo(29, 74)
      ..lineTo(18, 30)
      ..lineTo(35, 48)
      ..lineTo(37, 23)
      ..lineTo(50, 44)
      ..lineTo(63, 23)
      ..lineTo(65, 48)
      ..lineTo(82, 30)
      ..lineTo(71, 74)
      ..close();

    _paintSilhouette(canvas, crown, fill, outline, shadow);
    _paintSilhouette(canvas, base, fill, outline, shadow);

    // Crown tips
    for (final pt in const [
      Offset(17, 26),
      Offset(36, 19),
      Offset(50, 16),
      Offset(64, 19),
      Offset(83, 26),
    ]) {
      final orb = Path()..addOval(Rect.fromCircle(center: pt, radius: 4.2));
      _paintSilhouette(canvas, orb, fill, outline, shadow);
    }
    canvas.drawLine(const Offset(31, 67), const Offset(69, 67), detail);
  }

  void _drawKing(
    Canvas canvas,
    Paint fill,
    Paint outline,
    Paint detail,
    Paint shadow,
  ) {
    final base = Path();
    _drawBasePedestal(base, 22, 78, 86);

    // Cross on top
    canvas.drawLine(const Offset(50, 10), const Offset(50, 26), outline..strokeWidth = 4.2);
    canvas.drawLine(const Offset(43, 16), const Offset(57, 16), outline);
    outline.strokeWidth = 3.2;

    final body = Path()
      ..moveTo(30, 74)
      ..lineTo(22, 43)
      ..quadraticBezierTo(25, 29, 41, 33)
      ..quadraticBezierTo(50, 24, 59, 33)
      ..quadraticBezierTo(75, 29, 78, 43)
      ..lineTo(70, 74)
      ..close();

    _paintSilhouette(canvas, body, fill, outline, shadow);
    _paintSilhouette(canvas, base, fill, outline, shadow);

    canvas.drawLine(const Offset(50, 33), const Offset(50, 62), detail);
    canvas.drawLine(const Offset(31, 66), const Offset(69, 66), detail);
  }

  @override
  bool shouldRepaint(covariant _ChessPiecePainter oldDelegate) =>
      oldDelegate.piece != piece;
}

