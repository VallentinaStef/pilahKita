import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../detection/detection.dart';
import '../../../detection/waste_detector.dart';
import '../../../detection/waste_suggestion.dart';
import '../../../domain/entities/waste_size.dart';
import '../../../domain/entities/waste_type.dart';
import '../../themes/app_colors.dart';
import '../../widgets/app_back_header.dart';
import '../../widgets/detection_painter.dart';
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
  WasteType? suggestedType;
  WasteSize? suggestedSize;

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
        final name =
            d.classId >= 0 && d.classId < detector.labels.length
                ? detector.labels[d.classId]
                : 'unknown';
        counts[name] = (counts[name] ?? 0) + 1;
      }
      final nextType = suggestWasteType(result, labels: detector.labels);
      final nextSize = suggestWasteSize(result, labels: detector.labels);
      if (!mounted) return;
      setState(() {
        loading = false;
        dets = result;
        imgSize = Size(uiImg.width.toDouble(), uiImg.height.toDouble());
        suggestedType = nextType;
        suggestedSize = nextSize;
        summary =
            counts.isEmpty
                ? 'Tidak ada sampah terdeteksi'
                : counts.entries.map((e) => '${e.key} x${e.value}').join(', ');
      });
    } catch (e) {
      developer.log('Deteksi gagal', error: e);
      if (!mounted) return;
      setState(() {
        loading = false;
        summary = 'Deteksi gagal';
      });
    }
  }

  void _usePhoto() {
    if (loading) return;
    Get.back<PhotoDetectionResult>(
      result: PhotoDetectionResult(
        imagePath: widget.imagePath,
        detections: dets,
        suggestedType: suggestedType,
        suggestedSize: suggestedSize,
      ),
    );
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
              AppBackHeader(
                title: 'Foto sampah',
                onBack: () => Get.back<PhotoDetectionResult>(),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: 420,
                            maxHeight: 420,
                          ),
                          child: AspectRatio(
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
                                      errorBuilder: (
                                        context,
                                        error,
                                        stackTrace,
                                      ) {
                                        return Container(
                                          color: AppColors.rejectBackground,
                                          alignment: Alignment.center,
                                          child: const Text(
                                            'Foto tidak tersedia',
                                          ),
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
                      else ...[
                        Text(
                          summary,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        if (suggestedType != null || suggestedSize != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: AppColors.primary.withValues(
                                  alpha: 0.25,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.auto_awesome,
                                  size: 14,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    suggestedSize != null
                                        ? 'Saran: ${suggestedType?.label ?? '-'} • ${suggestedSize!.label} (${wasteSizeWeightRangeLabel(suggestedSize!)})'
                                        : 'Saran: ${suggestedType?.label ?? '-'} • -',
                                    style: const TextStyle(
                                      color: AppColors.primary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Opacity(
                opacity: loading ? 0.5 : 1.0,
                child: AbsorbPointer(
                  absorbing: loading,
                  child: AppButton(
                    text: 'Pakai foto',
                    onPressed: _usePhoto,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              AppButton(
                text: 'Ulangi foto',
                outlined: true,
                onPressed: () => Get.back<PhotoDetectionResult>(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
