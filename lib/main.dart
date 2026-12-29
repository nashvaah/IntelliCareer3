import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'firebase_options.dart';
import 'routing/app_router.dart';
import 'routing/app_routes.dart';
import 'services/auth_controller.dart';
import 'services/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await ThemeController.instance.loadSavedTheme();

  bool firebaseReady = false;
  if (DefaultFirebaseOptions.isConfigured) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      firebaseReady = true;
    } catch (e) {
      debugPrint('Firebase initialization failed: $e');
      firebaseReady = false;
    }
  }

  final authController = AuthController(
    repository: FirebaseAuthRepository(isFirebaseReady: firebaseReady),
  );
  if (firebaseReady) {
    await authController.restoreSession();
  }

  runApp(
    IntelliCareerApp(
      authController: authController,
      themeController: ThemeController.instance,
    ),
  );
}

class IntelliCareerApp extends StatelessWidget {
  const IntelliCareerApp({
    super.key,
    required this.authController,
    this.themeController,
    this.useGoogleFonts = true,
  });

  final AuthController authController;
  final ThemeController? themeController;
  final bool useGoogleFonts;

  @override
  Widget build(BuildContext context) {
    final activeThemeController = themeController ?? ThemeController.instance;
    final router = AppRouter(authController: authController);
    final initialRoute = authController.isAuthenticated &&
            authController.currentUser != null
        ? AppRoutes.dashboardRouteForRole(
            authController.activeRole ?? authController.currentUser!.role,
          )
        : AppRoutes.login;

    return ListenableBuilder(
      listenable: activeThemeController,
      builder: (context, _) {
        return MaterialApp(
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.buildLightTheme(useGoogleFonts: useGoogleFonts),
          darkTheme: AppTheme.buildDarkTheme(useGoogleFonts: useGoogleFonts),
          themeMode: activeThemeController.themeMode,
          initialRoute: initialRoute,
          onGenerateRoute: router.onGenerateRoute,
        );
      },
    );
  }
}
