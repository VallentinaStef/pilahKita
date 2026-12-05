import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../pages/report-making/gallery_page.dart';
import '../pages/report-making/photo_preview_page.dart';

class CameraPageController extends GetxController with WidgetsBindingObserver {
  final cameraController = Rxn<CameraController>();
  final errorMessage = RxnString();
  final isFlashOn = false.obs;
  final isTakingPicture = false.obs;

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

      final controller = CameraController(
        backCamera,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      await controller.setFlashMode(FlashMode.off);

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
    final imagePath = await Get.to<String>(
      () => PhotoPreviewPage(imagePath: path),
    );
    if (imagePath != null && !isClosed) {
      Get.back(result: imagePath);
    }
  }

  Future<void> openGallery() async {
    final imagePath = await Get.to<String>(() => const GalleryPage());
    if (imagePath != null && !isClosed) {
      Get.back(result: imagePath);
    }
  }
}
