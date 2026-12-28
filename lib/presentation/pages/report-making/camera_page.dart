import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../controllers/camera_controller.dart';
import '../../themes/app_colors.dart';
import '../../widgets/scan_corner.dart';

class CameraPage extends StatelessWidget {
  CameraPage({super.key});

  final controller = Get.put(CameraPageController());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: Obx(() {
              final error = controller.errorMessage.value;
              final camera = controller.cameraController.value;

              if (error != null) {
                return Center(
                  child: Text(
                    error,
                    style: const TextStyle(color: Colors.white),
                  ),
                );
              }
              if (camera == null || !camera.value.isInitialized) {
                return const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                );
              }

              final previewSize = camera.value.previewSize!;
              return ClipRect(
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: previewSize.height,
                    height: previewSize.width,
                    child: CameraPreview(camera),
                  ),
                ),
              );
            }),
          ),

          // dim layer + pinch to zoom
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onScaleStart: controller.onScaleStart,
              onScaleUpdate: controller.onScaleUpdate,
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.08)),
            ),
          ),

          Column(
            children: [
              // area kamera
              Expanded(
                child: SafeArea(
                  bottom: false,
                  child: Stack(
                    children: [
                      // tombol tutup
                      Positioned(
                        top: 16,
                        left: 16,
                        child: GestureDetector(
                          onTap: Get.back,
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.black.withValues(alpha: 0.35),
                            ),
                            child: const Icon(Icons.close, color: Colors.white),
                          ),
                        ),
                      ),

                      // panduan jarak foto
                      Positioned(
                        top: 72,
                        left: 24,
                        right: 24,
                        child: Align(
                          alignment: Alignment.center,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.straighten,
                                  color: Colors.white,
                                  size: 16,
                                ),
                                SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Ambil foto dari jarak ±1–2 meter',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // dekorasi bingkai kamera
                      Center(
                        child: SizedBox(
                          width: 250,
                          height: 320,
                          child: Stack(
                            children: [
                              const Align(
                                alignment: Alignment.topLeft,
                                child: ScanCorner(corner: Alignment.topLeft),
                              ),
                              const Align(
                                alignment: Alignment.topRight,
                                child: ScanCorner(corner: Alignment.topRight),
                              ),
                              const Align(
                                alignment: Alignment.bottomLeft,
                                child: ScanCorner(corner: Alignment.bottomLeft),
                              ),
                              const Align(
                                alignment: Alignment.bottomRight,
                                child: ScanCorner(
                                  corner: Alignment.bottomRight,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // slider zoom
                      Positioned(
                        left: 24,
                        right: 24,
                        bottom: 12,
                        child: Obx(() {
                          final min = controller.minZoom.value;
                          final max = controller.maxZoom.value;
                          if (max <= min) return const SizedBox.shrink();
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.zoom_out,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                Expanded(
                                  child: Slider(
                                    value:
                                        controller.zoom.value
                                            .clamp(min, max)
                                            .toDouble(),
                                    min: min,
                                    max: max,
                                    activeColor: Colors.white,
                                    inactiveColor: Colors.white30,
                                    onChanged: controller.setZoom,
                                  ),
                                ),
                                const Icon(
                                  Icons.zoom_in,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${controller.zoom.value.toStringAsFixed(1)}x',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
              ),

              // bar bawah
              Container(
                width: double.infinity,
                color: Colors.black.withValues(alpha: 0.7),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 20,
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // galeri
                      GestureDetector(
                        onTap: controller.openGallery,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: AppColors.border,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.photo_library_outlined,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Galeri',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // cekrek
                      GestureDetector(
                        onTap: controller.takePicture,
                        child: Container(
                          width: 76,
                          height: 76,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.primary,
                            border: Border.all(
                              color: AppColors.border,
                              width: 4,
                            ),
                          ),
                        ),
                      ),

                      // flash
                      GestureDetector(
                        onTap: controller.toggleFlash,
                        child: Obx(
                          () => Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: 0.12),
                            ),
                            child: Icon(
                              controller.isFlashOn.value
                                  ? Icons.flash_on
                                  : Icons.flash_off,
                              color:
                                  controller.isFlashOn.value
                                      ? Colors.amber
                                      : Colors.white,
                              size: 26,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
