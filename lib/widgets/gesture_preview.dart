import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:pandorax_auto_touch/models/saved_gesture.dart';

class GesturePreviewPainter extends CustomPainter {
  const GesturePreviewPainter({
    required this.startX,
    required this.startY,
    required this.endX,
    required this.endY,
    this.pathPoints = const [],
  });

  final double startX;
  final double startY;
  final double endX;
  final double endY;
  final List<GesturePoint> pathPoints;

  @override
  void paint(Canvas canvas, Size size) {
    const color = Color(0xFFB8F34A);
    final start = Offset(startX * size.width, startY * size.height);
    final end = Offset(endX * size.width, endY * size.height);
    final stroke = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    if (pathPoints.length > 1) {
      final path = Path()
        ..moveTo(
          pathPoints.first.x * size.width,
          pathPoints.first.y * size.height,
        );
      for (final point in pathPoints.skip(1)) {
        path.lineTo(point.x * size.width, point.y * size.height);
      }
      canvas.drawPath(path, stroke);
    } else {
      canvas.drawLine(start, end, stroke);
    }
    canvas.drawCircle(start, 3, Paint()..color = Colors.white70);
    canvas.drawCircle(end, 3, Paint()..color = color);

    final angle = math.atan2(end.dy - start.dy, end.dx - start.dx);
    const arrowLength = 6.0;
    final first = Offset(
      end.dx - arrowLength * math.cos(angle - math.pi / 6),
      end.dy - arrowLength * math.sin(angle - math.pi / 6),
    );
    final second = Offset(
      end.dx - arrowLength * math.cos(angle + math.pi / 6),
      end.dy - arrowLength * math.sin(angle + math.pi / 6),
    );
    canvas.drawLine(end, first, stroke);
    canvas.drawLine(end, second, stroke);
  }

  @override
  bool shouldRepaint(covariant GesturePreviewPainter oldDelegate) =>
      oldDelegate.startX != startX ||
      oldDelegate.startY != startY ||
      oldDelegate.endX != endX ||
      oldDelegate.endY != endY ||
      oldDelegate.pathPoints != pathPoints;
}
