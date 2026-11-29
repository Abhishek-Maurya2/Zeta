import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mindmap_edge.dart';

/// CustomPainter that renders clean Cubic Bézier S-curve branches
/// with depth-based tonal colors and subtle focus emphasis.
class MindMapEdgePainter extends CustomPainter {
  final List<MindMapEdge> edges;
  final String? hoveredNodeId;
  final bool isDark;
  final Rect? visibleRect;

  static final Paint _highlightHaloPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  static final Paint _corePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  static final Paint _anchorPaint = Paint()
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;

  const MindMapEdgePainter({
    required this.edges,
    this.hoveredNodeId,
    this.isDark = false,
    this.visibleRect,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (edges.isEmpty) return;

    final hasFocus = hoveredNodeId != null;

    for (final edge in edges) {
      if (visibleRect != null) {
        final edgeBounds =
            Rect.fromPoints(edge.startPoint, edge.endPoint).inflate(28.0);
        if (!edgeBounds.overlaps(visibleRect!)) {
          continue;
        }
      }

      final isHighlighted =
          hasFocus &&
          (edge.sourceId == hoveredNodeId || edge.targetId == hoveredNodeId);

      final strokeWidth =
          isHighlighted ? edge.strokeWidth + 0.8 : edge.strokeWidth;

      final start = edge.startPoint;
      final end = edge.endPoint;

      final Path path;
      if (edge.isVertical) {
        final dy = end.dy - start.dy;
        final absDy = dy.abs();
        final signY = dy >= 0 ? 1.0 : -1.0;
        final c1Y = start.dy + signY * (absDy * 0.54);
        final c2Y = end.dy - signY * (absDy * 0.46);
        path = Path()
          ..moveTo(start.dx, start.dy)
          ..cubicTo(start.dx, c1Y, end.dx, c2Y, end.dx, end.dy);
      } else {
        final dx = end.dx - start.dx;
        final absDx = dx.abs();
        final signX = dx >= 0 ? 1.0 : -1.0;
        final c1X = start.dx + signX * (absDx * 0.54);
        final c2X = end.dx - signX * (absDx * 0.46);
        path = Path()
          ..moveTo(start.dx, start.dy)
          ..cubicTo(c1X, start.dy, c2X, end.dy, end.dx, end.dy);
      }

      if (isHighlighted) {
        _highlightHaloPaint
          ..color = edge.color.withValues(alpha: isDark ? 0.24 : 0.16)
          ..strokeWidth = strokeWidth + 4.5;
        canvas.drawPath(path, _highlightHaloPaint);
      }

      final double lineAlpha;
      if (isHighlighted) {
        lineAlpha = 1.0;
      } else if (hasFocus) {
        lineAlpha = isDark ? 0.40 : 0.35;
      } else {
        lineAlpha = isDark ? 0.90 : 0.84;
      }

      final strokeColor = edge.color.withValues(alpha: lineAlpha);
      _corePaint
        ..color = strokeColor
        ..strokeWidth = strokeWidth;
      canvas.drawPath(path, _corePaint);

      _anchorPaint.color = strokeColor;
      final anchorRadius =
          isHighlighted ? strokeWidth * 1.35 : strokeWidth * 1.15;
      canvas.drawCircle(end, anchorRadius, _anchorPaint);
    }
  }

  @override
  bool shouldRepaint(covariant MindMapEdgePainter oldDelegate) {
    return oldDelegate.hoveredNodeId != hoveredNodeId ||
        oldDelegate.isDark != isDark ||
        oldDelegate.visibleRect != visibleRect ||
        !listEquals(oldDelegate.edges, edges);
  }
}
