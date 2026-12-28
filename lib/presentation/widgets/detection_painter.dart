import 'package:flutter/material.dart';
import '../../detection/detection.dart';

class DetectionPainter extends CustomPainter {
  final List<Detection> dets;
  final List<String> labels;
  final Size imageSize; // ukuran asli foto
  final BoxFit fit; // harus sama dengan fit pada Image.file

  DetectionPainter(
    this.dets,
    this.labels,
    this.imageSize, {
    this.fit = BoxFit.contain,
  });

  Color _color(String name) {
    switch (name.trim().toLowerCase()) {
      case 'biodegradable':
        return Colors.green.shade600;
      case 'trash_bag':
        return Colors.deepOrange.shade600;
      default:
        return Colors.blue.shade600;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Cari area tempat foto benar-benar tampil di layar
    final fitted = applyBoxFit(fit, imageSize, size);
    final dst = Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & size,
    );

    for (final d in dets) {
      final name =
          d.classId >= 0 && d.classId < labels.length
              ? labels[d.classId]
              : 'unknown';
      final color = _color(name);

      // Koordinat kotak dari model: 0..1, diubah jadi piksel layar
      final rect = Rect.fromLTRB(
        dst.left + d.box.l * dst.width,
        dst.top + d.box.t * dst.height,
        dst.left + d.box.r * dst.width,
        dst.top + d.box.b * dst.height,
      );

      canvas.drawRect(
        rect,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: ' $name ${(d.score * 100).toStringAsFixed(0)}% ',
          style: TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            backgroundColor: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      // Label di atas kotak; kalau tidak muat, taruh di dalam kotak
      final labelY = rect.top - tp.height < 0 ? rect.top : rect.top - tp.height;
      tp.paint(canvas, Offset(rect.left, labelY));
    }
  }

  @override
  bool shouldRepaint(covariant DetectionPainter old) =>
      old.dets != dets ||
      old.labels != labels ||
      old.imageSize != imageSize ||
      old.fit != fit;
}
