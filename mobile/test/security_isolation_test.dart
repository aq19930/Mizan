import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/config/build_flags.dart';
import 'package:mobile/core/network/dio_client.dart';
import 'package:mobile/core/routing/app_router.dart';
import 'package:mobile/features/auth/presentation/auth_state_provider.dart';
import 'package:mobile/features/bank_parser/presentation/parser_debug_screen.dart';
import 'package:mobile/features/bank_parser/sms_analysis.dart';
import 'package:mobile/features/bank_parser/sms_inbox.dart';
import 'package:mobile/features/home/data/models/dashboard_model.dart';
import 'package:mobile/features/home/presentation/dashboard_provider.dart';
import 'package:mobile/features/more/presentation/more_screen.dart';
import 'package:mobile/features/transactions/data/models/transaction_model.dart';
import 'package:mobile/features/transactions/presentation/transactions_provider.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Task 1.13 — SEC-13 Android Release Signing Guard', () {
    test('build.gradle.kts removes debug signing fallback and enforces external credentials', () {
      final gradleFile = File('android/app/build.gradle.kts');
      expect(gradleFile.existsSync(), isTrue);
      final content = gradleFile.readAsStringSync();

      expect(content, isNot(contains('signingConfigs.getByName("debug")')));
      expect(content, contains('key.properties'));
      expect(content, contains('MIZAN_UPLOAD_STORE_FILE'));
      expect(content, contains('MIZAN_UPLOAD_STORE_PASSWORD'));
      expect(content, contains('MIZAN_UPLOAD_KEY_ALIAS'));
      expect(content, contains('MIZAN_UPLOAD_KEY_PASSWORD'));
      expect(content, contains('GradleException'));
      expect(content, contains('Fallback to debug signing is disabled'));
    });

    test('.gitignore excludes Android keystores and key.properties', () {
      final gitignore = File('.gitignore').readAsStringSync();
      expect(gitignore, contains('android/key.properties'));
      expect(gitignore, contains('*.jks'));
      expect(gitignore, contains('*.keystore'));
    });
  });

  group('Task 1.13 — SEC-16 Multi-User SMS Queue & Session Cache Isolation', () {
    Dio buildSyntheticAuthDio() {
      return Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              if (options.path == '/auth/login') {
                final email = (options.data as Map<String, dynamic>)['email'] as String;
                final isUserA = email.startsWith('user-a');
                final id = isUserA ? 'user-a-synthetic' : 'user-b-synthetic';
                return handler.resolve(
                  Response(
                    requestOptions: options,
                    statusCode: 200,
                    data: {
                      'userId': id,
                      'email': email,
                      'fullName': isUserA ? 'Synthetic User A' : 'Synthetic User B',
                      'accessToken': 'hdr.$id.sig',
                      'refreshToken': 'refresh-$id',
                    },
                  ),
                );
              }
              if (options.path == '/auth/logout') {
                return handler.resolve(
                  Response(requestOptions: options, statusCode: 200, data: {'ok': true}),
                );
              }
              if (options.path == '/messages/classify') {
                return handler.resolve(
                  Response(requestOptions: options, statusCode: 200, data: {'kind': 'PURCHASE'}),
                );
              }
              if (options.path == '/transactions') {
                final authHeader = options.headers['Authorization']?.toString() ?? '';
                final isUserA = authHeader.contains('user-a-synthetic');
                return handler.resolve(
                  Response(
                    requestOptions: options,
                    statusCode: 200,
                    data: [
                      {
                        'id': isUserA ? 'tx-a-1' : 'tx-b-1',
                        'walletId': isUserA ? 'w-a' : 'w-b',
                        'transactionType': TransactionTypeCode.purchase,
                        'amount': isUserA ? 111.0 : 222.0,
                        'merchant': isUserA ? 'Merchant A' : 'Merchant B',
                        'transactionDate': DateTime.utc(2026, 1, 15).toIso8601String(),
                      }
                    ],
                  ),
                );
              }
              return handler.resolve(
                Response(requestOptions: options, statusCode: 200, data: {}),
              );
            },
          ),
        );
    }

    testWidgets('Pending SMS review item for User A never appears for User B or after logout', (tester) async {
      tester.view.physicalSize = const Size(1000, 1900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      FlutterSecureStorage.setMockInitialValues({});
      const store = FlutterSecureStorage();
      final dio = buildSyntheticAuthDio();
      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(dio),
          secureStorageProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      // 1. User A logs in and queues a synthetic SMS message
      final loggedInA = await tester.runAsync(
        () => container.read(authStateProvider.notifier).login('user-a@synthetic.test', 'Pass1234!'),
      );
      expect(loggedInA, isTrue);
      await tester.runAsync(() => store.write(key: 'smsOwner', value: 'user-a-synthetic'));

      binding.defaultBinaryMessenger.setMockMethodCallHandler(smsChannel, (call) async {
        if (call.method == 'message') {
          return {
            'text': 'شراء 75.50 ريال لدى متجر أ الاصطناعي',
            'sender': 'SyntheticBankA',
            'time': 1700000000000,
          };
        }
        return false;
      });
      addTearDown(() {
        binding.defaultBinaryMessenger.setMockMethodCallHandler(smsChannel, null);
      });

      final queued = await tester.runAsync(() => processSms(store, dio));
      expect(queued, isTrue);

      // Verify User A sees their 1 pending item
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SmsInbox()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('بانتظار موافقتك (1)'), findsOneWidget);

      // 2. User A logs out -> queue immediately clears, reviewPending resets, tokens & smsOwner removed
      reviewPending = true;
      await tester.runAsync(() => container.read(authStateProvider.notifier).logout());
      await tester.pumpAndSettle();

      expect(reviewPending, isFalse);
      expect(await tester.runAsync(() => store.read(key: 'owner')), isNull);
      expect(await tester.runAsync(() => store.read(key: 'smsOwner')), isNull);
      expect(find.text('بانتظار موافقتك (0)'), findsOneWidget);

      // 3. User B logs in -> User A's pending item MUST NOT appear in User B's queue
      final loggedInB = await tester.runAsync(
        () => container.read(authStateProvider.notifier).login('user-b@synthetic.test', 'Pass1234!'),
      );
      expect(loggedInB, isTrue);
      await tester.pumpAndSettle();

      expect(await tester.runAsync(() => store.read(key: 'owner')), 'user-b-synthetic');
      expect(await tester.runAsync(() => store.read(key: 'smsOwner')), isNull);
      expect(find.text('بانتظار موافقتك (0)'), findsOneWidget);

      // Background SMS intake must NOT run for User B without explicit opt-in
      expect(await tester.runAsync(() => processSms(store, dio)), isFalse);
    });

    test('Account switch invalidates Riverpod financial caches', () async {
      FlutterSecureStorage.setMockInitialValues({});
      const store = FlutterSecureStorage();
      final dio = buildSyntheticAuthDio();
      // Attach token header manually via interceptor for test Dio
      dio.interceptors.insert(
        0,
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            final token = await store.read(key: 'mizan_access_token');
            if (token != null) {
              options.headers['Authorization'] = 'Bearer $token';
            }
            handler.next(options);
          },
        ),
      );

      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(dio),
          secureStorageProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authStateProvider.notifier).login('user-a@synthetic.test', 'Pass1234!');
      final txA = await container.read(transactionsProvider.future);
      expect(txA.single.merchant, 'Merchant A');

      await container.read(authStateProvider.notifier).logout();
      await container.read(authStateProvider.notifier).login('user-b@synthetic.test', 'Pass1234!');

      final txB = await container.read(transactionsProvider.future);
      expect(txB.single.merchant, 'Merchant B');
    });
  });

  group('Task 1.13 — SEC-17 Hide Parser Debug Screen & Dev Routes in Release', () {
    testWidgets('MoreScreen hides Bank Parser Playground when debugToolsEnabledProvider is false', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [debugToolsEnabledProvider.overrideWithValue(false)],
          child: const MaterialApp(
            locale: Locale('ar'),
            supportedLocales: [Locale('ar'), Locale('en')],
            localizationsDelegates: [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: MoreScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('مختبر معالجة الرسائل البنكية'), findsNothing);
      expect(find.text('Bank Parser Playground'), findsNothing);
    });

    testWidgets('buildAppRouter(isReleaseMode: true) blocks /debug/parser route', (tester) async {
      final router = buildAppRouter(
        isReleaseMode: true,
        initialLocation: AppRoutes.home,
      );
      addTearDown(router.dispose);
      final emptyDashboard = DashboardModel(
        currentBalance: 0,
        spentToday: 0,
        dailyLimit: 0,
        expectedTomorrow: 0,
        budgetHealth: 'Safe',
        recentTransactions: const [],
        spendingByCategory: const [],
        aiInsightAr: '',
        aiInsightEn: '',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            debugToolsEnabledProvider.overrideWithValue(false),
            dashboardProvider.overrideWith((ref) async => emptyDashboard),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('en'),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
          ),
        ),
      );
      await tester.pump();

      router.go(AppRoutes.parserDebug);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(ParserDebugScreen), findsNothing);
      expect(router.routeInformationProvider.value.uri.path, AppRoutes.home);
    });
  });
}
