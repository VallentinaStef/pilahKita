import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';

import '../../detection/waste_suggestion.dart';
import '../pages/report-making/photo_preview_page.dart';

class CameraPageController extends GetxController with WidgetsBindingObserver {
  final cameraController = Rxn<CameraController>();
  final errorMessage = RxnString();
  final isFlashOn = false.obs;
  final isTakingPicture = false.obs;

  final _picker = ImagePicker();

  // zoom
  final zoom = 1.0.obs;
  final minZoom = 1.0.obs;
  final maxZoom = 1.0.obs;
  double _baseZoom = 1.0;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    initCamera();
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    cameraController.value?.dispose();
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      final controller = cameraController.value;
      cameraController.value = null;
      controller?.dispose();
    } else if (state == AppLifecycleState.resumed &&
        cameraController.value == null) {
      initCamera();
    }
  }

  Future<void> initCamera() async {
    errorMessage.value = null;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        errorMessage.value = 'Kamera tidak ditemukan';
        return;
      }

      final backCamera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      // Best quality first, fall back if this phone can't do it.
      CameraController? controller;
      for (final preset in const [
        ResolutionPreset.max,
        ResolutionPreset.veryHigh,
        ResolutionPreset.high,
      ]) {
        final c = CameraController(backCamera, preset, enableAudio: false);
        try {
          await c.initialize();
          controller = c;
          break;
        } on CameraException catch (e) {
          await c.dispose();
          if (e.code == 'CameraAccessDenied') rethrow;
        }
      }
      if (controller == null) {
        errorMessage.value = 'Gagal membuka kamera';
        return;
      }

      await controller.setFlashMode(FlashMode.off);

      minZoom.value = await controller.getMinZoomLevel();
      maxZoom.value = await controller.getMaxZoomLevel();
      zoom.value = (1.0).clamp(minZoom.value, maxZoom.value).toDouble();
      await controller.setZoomLevel(zoom.value);

      if (isClosed) {
        await controller.dispose();
        return;
      }
      isFlashOn.value = false;
      cameraController.value = controller;
    } on CameraException catch (e) {
      errorMessage.value =
          e.code == 'CameraAccessDenied'
              ? 'Izin kamera ditolak'
              : 'Gagal membuka kamera';
    }
  }

  // ---- zoom ----
  Future<void> setZoom(double value) async {
    final controller = cameraController.value;
    if (controller == null || !controller.value.isInitialized) return;
    final z = value.clamp(minZoom.value, maxZoom.value).toDouble();
    try {
      await controller.setZoomLevel(z);
      zoom.value = z;
    } on CameraException {
      return;
    }
  }

  void onScaleStart(ScaleStartDetails details) => _baseZoom = zoom.value;

  void onScaleUpdate(ScaleUpdateDetails details) {
    if (details.pointerCount < 2) return; // pinch only
    setZoom(_baseZoom * details.scale);
  }

  // ---- flash ----
  Future<void> toggleFlash() async {
    final controller = cameraController.value;
    if (controller == null || !controller.value.isInitialized) return;

    final next = !isFlashOn.value;
    try {
      await controller.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      isFlashOn.value = next;
    } on CameraException {
      return;
    }
  }

  // ---- take photo ----
  Future<void> takePicture() async {
    final controller = cameraController.value;
    if (controller == null ||
        !controller.value.isInitialized ||
        isTakingPicture.value) {
      return;
    }

    isTakingPicture.value = true;
    try {
      final file = await controller.takePicture();
      await openPreview(file.path);
    } on CameraException {
      Get.snackbar('Gagal', 'Tidak bisa mengambil foto');
    } finally {
      isTakingPicture.value = false;
    }
  }

  Future<void> openPreview(String path) async {
    final result = await Get.to<PhotoDetectionResult>(
      () => PhotoPreviewPage(imagePath: path),
    );
    if (result != null && !isClosed) {
      Get.back<PhotoDetectionResult>(result: result);
    }
  }

  // ---- real phone gallery ----
  Future<void> openGallery() async {
    try {
      final picked = await _picker.pickImage(source: ImageSource.gallery);
      if (picked == null || isClosed) return; // user cancelled
      await openPreview(picked.path); // same preview + detection as camera
    } catch (e) {
      Get.snackbar('Gagal', 'Tidak bisa membuka galeri');
    }
  }
}
