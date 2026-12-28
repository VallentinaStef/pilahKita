import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pilahkita/detection/waste_detector.dart';
import 'presentation/themes/app_theme.dart';
import 'di/dependency_injection.dart';
import 'presentation/pages/auth/login_page.dart';
import 'routes/app_router.dart';

final detector = WasteDetector();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  DependencyInjection.init();
  await detector.load();
  Get.put(detector);
  runApp(const PilahKitaApp());
}

class PilahKitaApp extends StatelessWidget {
  const PilahKitaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'PilahKita',
      theme: AppTheme.light,
      getPages: AppRouter.pages,
      home: const LoginPage(),
    );
  }
}
