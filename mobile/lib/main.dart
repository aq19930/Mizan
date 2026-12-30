import 'package:flutter/foundation.dart';
import 'features/bank_parser/sms_analysis.dart';
import 'core/network/dio_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/localization/locale_provider.dart';
import 'core/notifications/notification_service.dart';
import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_palette_provider.dart';
import 'core/theme/theme_provider.dart';
import 'l10n/app_localizations.dart';

@pragma('vm:entry-point')
Future<void> smsMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final container = ProviderContainer();
  var notify = false;
  try {
    notify = await processSms(
      container.read(secureStorageProvider),
      container.read(dioProvider),
    );
  } finally {
    container.dispose();
    await smsChannel.invokeMethod('done', notify);
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await NotificationService().initialize();
  } catch (_) {}
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    smsChannel.setMethodCallHandler((call) async {
      if (call.method == 'review') {
        final path = appRouter.routeInformationProvider.value.uri.path;
        if (path == '/sms') {
          appRouter.replace('/sms');
        } else if (path == '/') {
          reviewPending = true;
        } else if (await const FlutterSecureStorage().read(key: 'owner') !=
                null &&
            ![AppRoutes.login, AppRoutes.auth].contains(path)) {
          appRouter.push('/sms');
        } else {
          reviewPending = true;
        }
      }
    });
    reviewPending = await smsChannel.invokeMethod<bool>('launch') == true;
  }
  runApp(const ProviderScope(child: MizanApp()));
}

class MizanApp extends ConsumerWidget {
  const MizanApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentLocale = ref.watch(localeProvider);
    final themeMode = ref.watch(themeModeProvider);
    final currentPalette = ref.watch(themePaletteProvider);
    final isArabic = currentLocale.languageCode == 'ar';

    return MaterialApp.router(
      title: 'MIZAN — ميزان',
      debugShowCheckedModeBanner: false,
      routerConfig: appRouter,
      locale: currentLocale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: AppTheme.lightTheme(isArabic: isArabic, palette: currentPalette),
      darkTheme: AppTheme.darkTheme(
        isArabic: isArabic,
        palette: currentPalette,
      ),
      themeMode: themeMode,
    );
  }
}
