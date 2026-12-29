import 'package:flutter_test/flutter_test.dart';
import 'package:intellicareer/core/theme/app_colors.dart';
import 'package:intellicareer/core/theme/app_theme.dart';
import 'package:intellicareer/services/auth_controller.dart';
import 'package:intellicareer/services/auth_service.dart';
import 'package:intellicareer/widgets/app_dropdown_field.dart';
import 'package:intellicareer/widgets/date_picker_field.dart';
import 'package:intellicareer/widgets/phone_number_field.dart';
import 'package:intellicareer/screens/auth/login_screen.dart';
import 'package:material_ui/material_ui.dart';

class _NoOpRepo implements AuthRepository {
  @override
  bool get isFirebaseReady => false;

  @override
  Future<bool> getRememberMePreference() async => false;

  @override
  Future<String?> getRememberedEmail() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Light Theme login inputs preserve exact original colors', (tester) async {
    final auth = AuthController(repository: _NoOpRepo());
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildLightTheme(useGoogleFonts: false),
        darkTheme: AppTheme.buildDarkTheme(useGoogleFonts: false),
        themeMode: ThemeMode.light,
        home: LoginScreen(authController: auth),
      ),
    );
    await tester.pumpAndSettle();

    final fields = tester.widgetList<EditableText>(find.byType(EditableText));
    expect(fields.length, equals(2));
    for (final field in fields) {
      expect(field.style.color, equals(AppColors.darkNavyBlue));
    }

    final theme = Theme.of(tester.element(find.byType(LoginScreen)));
    expect(theme.brightness, equals(Brightness.light));
    expect(theme.inputDecorationTheme.fillColor, equals(AppColors.offWhite));
  });

  testWidgets('Dark Theme login email & password fields use high-contrast light text on dark background', (tester) async {
    final auth = AuthController(repository: _NoOpRepo());
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildLightTheme(useGoogleFonts: false),
        darkTheme: AppTheme.buildDarkTheme(useGoogleFonts: false),
        themeMode: ThemeMode.dark,
        home: LoginScreen(authController: auth),
      ),
    );
    await tester.pumpAndSettle();

    final emailField = find.byKey(const Key('login_email_field'));
    await tester.enterText(
      find.descendant(of: emailField, matching: find.byType(TextFormField)),
      'student@college.edu',
    );
    await tester.enterText(
      find.byKey(const Key('login_password_field')),
      'Secret@123',
    );
    await tester.pumpAndSettle();

    final fields = tester.widgetList<EditableText>(find.byType(EditableText));
    expect(fields.length, equals(2));
    for (final field in fields) {
      expect(field.style.color, equals(AppColors.darkTextPrimary));
      expect(field.cursorColor, equals(AppColors.brightCyanBlue));
    }

    final theme = Theme.of(tester.element(find.byType(LoginScreen)));
    expect(theme.brightness, equals(Brightness.dark));
    expect(
      theme.inputDecorationTheme.fillColor,
      equals(AppColors.darkSurfaceElevated),
    );
    expect(
      find.byKey(const Key('login_toggle_password_visibility')),
      findsOneWidget,
    );
  });

  testWidgets('System Default follows device Dark Mode automatically', (tester) async {
    final auth = AuthController(repository: _NoOpRepo());
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildLightTheme(useGoogleFonts: false),
        darkTheme: AppTheme.buildDarkTheme(useGoogleFonts: false),
        themeMode: ThemeMode.system,
        home: LoginScreen(authController: auth),
      ),
    );
    await tester.pumpAndSettle();

    final fields = tester.widgetList<EditableText>(find.byType(EditableText));
    for (final field in fields) {
      expect(field.style.color, equals(AppColors.darkTextPrimary));
    }
    final theme = Theme.of(tester.element(find.byType(LoginScreen)));
    expect(theme.brightness, equals(Brightness.dark));
  });

  testWidgets('Dropdown, DatePicker, and Phone fields render light text in Dark Theme', (tester) async {
    final phoneCtrl = TextEditingController(text: '9876543210');
    addTearDown(phoneCtrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildLightTheme(useGoogleFonts: false),
        darkTheme: AppTheme.buildDarkTheme(useGoogleFonts: false),
        themeMode: ThemeMode.dark,
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                AppDropdownField<String>(
                  label: 'Department',
                  value: 'Computer Science',
                  items: const [
                    DropdownMenuItem(
                      value: 'Computer Science',
                      child: Text('Computer Science'),
                    ),
                  ],
                  onChanged: (_) {},
                ),
                const SizedBox(height: 12),
                DatePickerField(
                  label: 'Date of Birth',
                  selectedDate: DateTime(2004, 5, 10),
                  onDateSelected: (_) {},
                ),
                const SizedBox(height: 12),
                IndianPhoneField(controller: phoneCtrl),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final phoneEditable =
        tester.widget<EditableText>(find.byType(EditableText));
    expect(phoneEditable.style.color, equals(AppColors.darkTextPrimary));
    expect(find.text('2004-05-10'), findsOneWidget);
    expect(find.text('Computer Science'), findsOneWidget);
  });
}
