import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/app_root.dart';
import 'screens/unsupported_platform_screen.dart';
import 'state/doctor_state.dart';
import 'theme/app_theme.dart';
import 'utils/app_initializer.dart';
import 'utils/platform_support.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializePlatformBindings();
  runApp(const ZaadPosDoctorApp());
}

class ZaadPosDoctorApp extends StatelessWidget {
  const ZaadPosDoctorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => DoctorState(),
      child: MaterialApp(
        title: 'ZaadPOS Doctor',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: PlatformSupport.supportsLocalDatabase
            ? const AppRoot()
            : const UnsupportedPlatformScreen(),
      ),
    );
  }
}
