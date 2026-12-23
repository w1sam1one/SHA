import 'package:flutter/material.dart';

/// What a sent message says about itself in the chat (0031), drawn with
/// the rings of the app's icon:
///
/// - one ring, in [sentColor]: the server has taken the message;
/// - two rings that link, in [readColor] and bolder, so that they stand
///   out ("lyser"): the contact has said that the message was shown. Not
///   the icon's green: in the app that colour means "verified in person"
///   and nothing else (`lib/ui/trust_display.dart`).
///
/// A screen reader gets [label] instead of the drawing.
class ReceiptRings extends StatelessWidget {
  const ReceiptRings({
    super.key,
    required this.read,
    required this.label,
    required this.sentColor,
    required this.readColor,
    this.height = 11,
  });

  final bool read;
  final String label;
  final Color sentColor;
  final Color readColor;
  final double height;

  /// How far the second ring's centre is from the first's, in diameters:
  /// they overlap as the rings of the icon do.
  static const double _step = 0.62;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: CustomPaint(
          size: Size(read ? height * (1 + _step) : height, height),
          painter: _RingsPainter(
            color: read ? readColor : sentColor,
            two: read,
          ),
        ),
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  const _RingsPainter({required this.color, required this.two});

  final Color color;
  final bool two;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.height * (two ? 0.2 : 0.13);
    final radius = (size.height - stroke) / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = color
      ..isAntiAlias = true;
    final y = size.height / 2;
    canvas.drawCircle(Offset(size.height / 2, y), radius, paint);
    if (!two) return;
    canvas.drawCircle(
      Offset(size.height / 2 + size.height * ReceiptRings._step, y),
      radius,
      paint,
    );
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.color != color || old.two != two;
}
