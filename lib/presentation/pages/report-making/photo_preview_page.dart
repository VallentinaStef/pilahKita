import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../detection/waste_detector.dart';
import '../../../detection/detection.dart';
import '../../widgets/detection_painter.dart';
import '../../themes/app_colors.dart';
import '../../widgets/app_back_header.dart';
import '../../widgets/primary_button.dart';

class PhotoPreviewPage extends StatefulWidget {
  const PhotoPreviewPage({super.key, required this.imagePath});

  final String imagePath;

  @override
  State<PhotoPreviewPage> createState() => _PhotoPreviewPageState();
}

class _PhotoPreviewPageState extends State<PhotoPreviewPage> {
  final detector = Get.find<WasteDetector>();
  bool loading = true;
  String summary = '';
  List<Detection> dets = [];
  Size? imgSize;

  @override
  void initState() {
    super.initState();
    _detect();
  }

  Future<void> _detect() async {
    try {
      final bytes = await File(widget.imagePath).readAsBytes();
      final uiImg = await decodeImageFromList(bytes); // hanya untuk ukuran foto
      final result = await detector.detectPhoto(bytes);

      final counts = <String, int>{};
      for (final d in result) {
        final name = detector.labels[d.classId];
        counts[name] = (counts[name] ?? 0) + 1;
        print('DETECTED $name ${(d.score * 100).toStringAsFixed(0)}%');
      }
      if (!mounted) return;
      setState(() {
        loading = false;
        dets = result;
        imgSize = Size(uiImg.width.toDouble(), uiImg.height.toDouble());
        summary =
            counts.isEmpty
                ? 'Tidak ada sampah terdeteksi'
                : counts.entries.map((e) => '${e.key} x${e.value}').join(', ');
      });
    } catch (e) {
      print('Deteksi gagal: $e');
      if (!mounted) return;
      setState(() {
        loading = false;
        summary = 'Deteksi gagal';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppBackHeader(title: 'Foto sampah', onBack: Get.back),
              const SizedBox(height: 24),
              AspectRatio(
                aspectRatio: 1,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    color: Colors.black12,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.file(
                          File(widget.imagePath),
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              color: AppColors.rejectBackground,
                              alignment: Alignment.center,
                              child: const Text('Foto tidak tersedia'),
                            );
                          },
                        ),
                        if (imgSize != null)
                          CustomPaint(
                            painter: DetectionPainter(
                              dets,
                              detector.labels,
                              imgSize!,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (loading)
                const Row(
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Mendeteksi sampah...',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                )
              else
                Text(
                  summary,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              const Spacer(),
              AppButton(
                text: 'Pakai foto',
                onPressed: () => Get.back(result: widget.imagePath),
              ),
              const SizedBox(height: 12),
              AppButton(
                text: 'Ulangi foto',
                outlined: true,
                onPressed: Get.back,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
