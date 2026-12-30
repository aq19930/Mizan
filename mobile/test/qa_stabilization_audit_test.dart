import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile/core/constants/app_constants.dart';
import 'package:mobile/core/date/riyadh_date.dart';
import 'package:mobile/core/money/sar_money.dart';
import 'package:mobile/core/network/dio_client.dart';
import 'package:mobile/features/bank_parser/data/models/field_confidence.dart';
import 'package:mobile/features/bank_parser/data/models/parsed_bank_transaction.dart';
import 'package:mobile/features/bank_parser/data/models/transaction_direction.dart';
import 'package:mobile/features/bank_parser/presentation/review_detected_transaction_screen.dart';
import 'package:mobile/features/budgets/data/models/budget_model.dart';
import 'package:mobile/features/budgets/presentation/budget_provider.dart';
import 'package:mobile/features/budgets/presentation/budget_screen.dart';
import 'package:mobile/features/commitments/data/models/commitment_model.dart';
import 'package:mobile/features/commitments/presentation/commitments_provider.dart';
import 'package:mobile/features/commitments/presentation/commitments_screen.dart';
import 'package:mobile/features/home/data/models/dashboard_model.dart';
import 'package:mobile/features/home/presentation/dashboard_provider.dart';
import 'package:mobile/features/home/presentation/home_screen.dart';
import 'package:mobile/features/transactions/data/models/transaction_model.dart';
import 'package:mobile/features/transactions/presentation/add_transaction_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FixedCommitmentsNotifier extends CommitmentsNotifier {
  _FixedCommitmentsNotifier(super.ref, List<CommitmentModel> items) {
    state = AsyncValue.data(items);
  }

  @override
  Future<void> loadCommitments() async {}
}

Widget _localizedApp(Widget child, {Locale locale = const Locale('en')}) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  );
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('1.12 — Transfers, Balances, Charts & Budgets Accuracy', () {
    test('transfers and fees compute exact halala debits and credits', () {
      final transferIn = TransactionModel.fromJson({
        'id': 'tr-in',
        'walletId': 'w-1',
        'transactionType': TransactionTypeCode.transferIn,
        'amount': 500.25,
        'fee': 0,
        'direction': 'IN',
        'merchant': 'Synthetic Sender',
        'transactionDate': '2026-03-01T10:00:00Z',
      });
      final transferOut = TransactionModel.fromJson({
        'id': 'tr-out',
        'walletId': 'w-1',
        'transactionType': TransactionTypeCode.transferOut,
        'amount': 200.00,
        'fee': 5.75,
        'direction': 'OUT',
        'merchant': 'Synthetic Recipient',
        'transactionDate': '2026-03-01T11:00:00Z',
      });
      final localTransfer = TransactionModel.fromJson({
        'id': 'tr-local',
        'walletId': 'w-1',
        'transactionType': TransactionTypeCode.localTransfer,
        'amount': 99.90,
        'fee': 0.58,
        'direction': 'OUT',
        'merchant': 'Synthetic Local Bank',
        'transactionDate': '2026-03-01T12:00:00Z',
      });

      expect(transferIn.isIncome, isTrue);
      expect(transferIn.effectiveTotalCreditMinor, 50025);
      expect(transferIn.effectiveTotalDebitMinor, 0);

      expect(transferOut.isExpense, isTrue);
      expect(transferOut.effectiveTotalDebitMinor, 20575);
      expect(transferOut.formattedTotalDebit, '205.75');

      expect(localTransfer.isExpense, isTrue);
      expect(localTransfer.effectiveTotalDebitMinor, 10048);
      expect(localTransfer.formattedTotalDebit, '100.48');

      // Net ledger impact: 1000.00 + 500.25 - 205.75 - 100.48 = 1194.02
      final endingMinor = 100000 +
          transferIn.effectiveTotalCreditMinor -
          transferOut.effectiveTotalDebitMinor -
          localTransfer.effectiveTotalDebitMinor;
      expect(endingMinor, 119402);
      expect(SarMoney.formatMinor(endingMinor), '1194.02');
    });

    test('DashboardModel defaults missing committedAmount to 0.0 (no invented 1592.0)', () {
      final model = DashboardModel.fromJson({});
      expect(model.currentBalance, 0.0);
      expect(model.committedAmount, 0.0);
      expect(model.availableToSpend, 0.0);
      expect(model.spentToday, 0.0);
      expect(model.dailyLimit, 0.0);
      expect(model.expectedTomorrow, 0.0);
    });

    testWidgets('HomeScreen shows real zero values and empty states — never invented figures', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      final emptyDashboard = DashboardModel(
        currentBalance: 0.0,
        committedAmount: 0.0,
        availableToSpend: 0.0,
        spentToday: 0.0,
        dailyLimit: 0.0,
        expectedTomorrow: 0.0,
        budgetHealth: 'Safe',
        recentTransactions: const [],
        spendingByCategory: const [],
        aiInsightAr: 'لا توجد بيانات بعد',
        aiInsightEn: 'No data yet',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dashboardProvider.overrideWith((ref) async => emptyDashboard),
          ],
          child: _localizedApp(const HomeScreen(), locale: const Locale('en')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('0.00 SAR'), findsNWidgets(4));
      expect(find.textContaining('4,862.50'), findsNothing);
      expect(find.textContaining('137.50'), findsNothing);
      expect(find.textContaining('120 - 165'), findsNothing);
      expect(find.text('1,250'), findsNothing);
      expect(find.text('Starbucks'), findsNothing);
      expect(find.text('Uber'), findsNothing);
    });

    testWidgets('HomeScreen renders negative balance and real category donut totals accurately', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      final dashboard = DashboardModel(
        currentBalance: -125.50,
        committedAmount: 200.0,
        availableToSpend: 0.0,
        spentToday: 45.25,
        dailyLimit: 150.0,
        expectedTomorrow: 80.50,
        budgetHealth: 'Caution',
        recentTransactions: const [],
        spendingByCategory: [
          CategorySpendingModel(
            categoryNameAr: 'فواتير',
            categoryNameEn: 'Utilities',
            icon: 'bolt',
            colorHex: '#3B82F6',
            spentAmount: 200.50,
            percentage: 66.8,
          ),
          CategorySpendingModel(
            categoryNameAr: 'مطاعم',
            categoryNameEn: 'Dining',
            icon: 'restaurant',
            colorHex: '#22C55E',
            spentAmount: 99.50,
            percentage: 33.2,
          ),
        ],
        aiInsightAr: 'تحقق',
        aiInsightEn: 'Check',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dashboardProvider.overrideWith((ref) async => dashboard),
          ],
          child: _localizedApp(const HomeScreen(), locale: const Locale('en')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('-125.50 SAR'), findsOneWidget);
      expect(find.text('45.25 SAR'), findsOneWidget);
      expect(find.text('150.00 SAR'), findsOneWidget);
      expect(find.text('80.50 SAR'), findsOneWidget);
      expect(find.text('300.00'), findsOneWidget);
      expect(find.text('Utilities'), findsOneWidget);
      expect(find.text('67%'), findsOneWidget);
      expect(find.text('Dining'), findsOneWidget);
      expect(find.text('33%'), findsOneWidget);
    });

    testWidgets('BudgetScreen handles empty and zero-limit budgets without fake 5,000 or NaN crash', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      final budgets = [
        BudgetModel(
          id: 'b-zero',
          categoryNameAr: 'أخرى',
          categoryNameEn: 'Zero Cap',
          categoryIcon: 'more_horiz',
          amount: 0.0,
          spent: 0.0,
          remaining: 0.0,
          percentage: 0.0,
          status: 'Safe',
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            budgetsProvider.overrideWith((ref) async => budgets),
          ],
          child: _localizedApp(const BudgetScreen(), locale: const Locale('en')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('5,000'), findsNothing);
      expect(find.text('0.00 SAR'), findsNWidgets(3));
      expect(find.text('Zero Cap'), findsOneWidget);
    });
  });

  group('1.13 — SEC-13 Task-Graph Guard & Authorization Boundaries', () {
    test('build.gradle.kts blocks task-graph release tasks (gradlew assemble/bundle) without credentials', () {
      final gradleFile = File('android/app/build.gradle.kts');
      expect(gradleFile.existsSync(), isTrue);
      final content = gradleFile.readAsStringSync();

      expect(content.contains('gradle.taskGraph.whenReady'), isTrue);
      expect(content.contains('hasReleaseTaskInGraph'), isTrue);
      expect(content.contains('signingConfigs.getByName("debug")'), isFalse);
    });

    test('dioProvider attaches Bearer token to protected endpoints and omits it on /auth/*', () async {
      FlutterSecureStorage.setMockInitialValues({
        AppConstants.storageKeyAccessToken: 'synthetic.jwt.token',
      });
      const store = FlutterSecureStorage();
      final container = ProviderContainer(
        overrides: [secureStorageProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final dio = container.read(dioProvider);
      final capturedHeaders = <String, Map<String, dynamic>>{};

      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            capturedHeaders[options.path] = Map<String, dynamic>.from(options.headers);
            handler.resolve(Response(requestOptions: options, statusCode: 200, data: {}));
          },
        ),
      );

      await dio.get('/wallets');
      await dio.post('/auth/login', data: {'email': 'a@example.org', 'password': 'x'});
      await dio.post('/auth/refresh', data: {'refreshToken': 'r-1'});

      expect(capturedHeaders['/wallets']?['Authorization'], 'Bearer synthetic.jwt.token');
      expect(capturedHeaders['/auth/login']?.containsKey('Authorization'), isFalse);
      expect(capturedHeaders['/auth/refresh']?.containsKey('Authorization'), isFalse);
    });
  });

  group('1.14 / 1.17 — No-Op Draft Toggles & Salary Candidate Confirmation', () {
    testWidgets('AddTransactionScreen keeps draft reference when tapping already-selected Expense toggle', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      var tick = 0;
      DateTime fakeNow() {
        tick += 1;
        return DateTime.utc(2026, 3, 15, 10, 0, tick * 15);
      }

      final posted = <Map<String, dynamic>>[];
      var failFirst = true;
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api'))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              if (options.path == '/wallets') {
                return handler.resolve(
                  Response(requestOptions: options, statusCode: 200, data: [{'id': 'w-1'}]),
                );
              }
              if (options.path == '/categories') {
                return handler.resolve(
                  Response(requestOptions: options, statusCode: 200, data: [{'id': 'cat-food', 'key': 'food'}]),
                );
              }
              if (options.path == '/transactions') {
                posted.add(Map<String, dynamic>.from(options.data as Map));
                if (failFirst) {
                  failFirst = false;
                  return handler.reject(
                    DioException(
                      requestOptions: options,
                      type: DioExceptionType.receiveTimeout,
                    ),
                  );
                }
                return handler.resolve(
                  Response(requestOptions: options, statusCode: 201, data: {'id': 'tx-ok'}),
                );
              }
              return handler.resolve(Response(requestOptions: options, statusCode: 200, data: []));
            },
          ),
        );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [dioProvider.overrideWithValue(dio)],
          child: _localizedApp(AddTransactionScreen(nowProvider: fakeNow), locale: const Locale('en')),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), '42.50');
      await tester.enterText(find.byType(TextField).at(1), 'Synthetic Cafe');

      final saveBtn = find.text('Save');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();
      expect(posted.length, 1);

      // Tap already-selected Expense toggle (no-op) and already-selected Food & Drinks chip (no-op)
      await tester.tap(find.text('Expense'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Food & Drinks'));
      await tester.pumpAndSettle();

      final retryBtn = find.text('Retry');
      await tester.ensureVisible(retryBtn);
      await tester.tap(retryBtn);
      await tester.pumpAndSettle();

      expect(posted.length, 2);
      expect(posted[1]['referenceNumber'], posted[0]['referenceNumber']);
      expect(posted[1]['transactionDate'], posted[0]['transactionDate']);
    });

    testWidgets('ReviewDetectedTransactionScreen salary confirmation posts SALARY + IN with preserved hash', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      Map<String, dynamic>? postedBody;
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api'))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              if (options.path == '/transactions/detected') {
                postedBody = Map<String, dynamic>.from(options.data as Map);
                return handler.resolve(Response(requestOptions: options, statusCode: 201, data: {'id': 'tx-sal'}));
              }
              return handler.resolve(Response(requestOptions: options, statusCode: 200, data: []));
            },
          ),
        );

      final candidate = ParsedBankTransactionDto(
        bank: 'Synthetic Bank',
        transactionType: 'TRANSFER_IN',
        direction: TransactionDirection.inDir,
        amount: 9500.00,
        fee: 0.0,
        totalDebit: 0.0,
        totalCredit: 9500.00,
        currency: 'SAR',
        merchant: 'Synthetic Employer',
        normalizedMerchant: 'SYNTHETIC EMPLOYER',
        salaryCandidate: true,
        category: 'Income',
        transactionDate: DateTime.utc(2026, 3, 27, 6, 0),
        confidence: const FieldConfidence(
          overall: 0.94,
          amount: 1.0,
          merchant: 0.9,
          date: 0.95,
          transactionType: 0.9,
        ),
        messageHash: 'hash-salary-001',
        rawMessagePreserved: 'Synthetic raw salary SMS must never be posted',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(dio),
            commitmentsProvider.overrideWith((ref) => _FixedCommitmentsNotifier(ref, const [])),
          ],
          child: _localizedApp(
            ReviewDetectedTransactionScreen(transaction: candidate),
            locale: const Locale('en'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final yesSalary = find.text('Yes, mark as Salary');
      await tester.ensureVisible(yesSalary);
      await tester.tap(yesSalary);
      await tester.pumpAndSettle();

      final confirm = find.text('Confirm & Save Transaction');
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();

      expect(postedBody, isNotNull);
      expect(postedBody!['transactionType'], 'SALARY');
      expect(postedBody!['direction'], 'IN');
      expect(postedBody!['merchant'], 'راتب شهري');
      expect(postedBody!['amount'], 9500.0);
      expect(postedBody!['messageHash'], 'hash-salary-001');
      expect(postedBody!.containsKey('rawMessage'), isFalse);
    });
  });

  group('1.17 — FIN-019 Calendar, Month-End, Leap Year & Commitments Tabs', () {
    test('RiyadhDate preserves leap-day and month-end dates and Riyadh midnight boundaries', () {
      expect(RiyadhDate.formatCalendarDayIsoUtc(DateTime(2024, 2, 29)), '2024-02-29T00:00:00.000Z');
      expect(RiyadhDate.formatCalendarDayIsoUtc(DateTime(2026, 1, 31)), '2026-01-31T00:00:00.000Z');
      expect(RiyadhDate.formatCalendarDayIsoUtc(DateTime(2026, 3, 1)), '2026-03-01T00:00:00.000Z');

      // 2026-02-28 21:30Z is already 2026-03-01 00:30 in Riyadh (+03:00).
      final riyadhMarch1Early = DateTime.utc(2026, 2, 28, 21, 30);
      expect(
        RiyadhDate.todayInRiyadh(now: riyadhMarch1Early),
        DateTime.utc(2026, 3, 1),
      );
      expect(
        RiyadhDate.daysUntilCalendarDay(DateTime.utc(2026, 3, 1), now: riyadhMarch1Early),
        0,
      );
      expect(
        RiyadhDate.daysUntilCalendarDay(DateTime.utc(2026, 2, 28), now: riyadhMarch1Early),
        -1,
      );
    });

    testWidgets('CommitmentsScreen separates Upcoming and Overdue cleanly and sums monthly totals via SarMoney', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      final today = RiyadhDate.todayInRiyadh();
      final yesterday = today.subtract(const Duration(days: 1));
      final inFiveDays = today.add(const Duration(days: 5));

      final items = [
        CommitmentModel(
          id: 'c-today',
          userId: 'u-1',
          title: 'Due Today Bill',
          category: 'Utilities',
          categoryNameAr: 'فواتير',
          categoryNameEn: 'Utilities',
          amount: 1200.50,
          frequency: 'Monthly',
          startDate: today,
          dueDate: today,
          nextDueDate: today,
          createdAt: today,
        ),
        CommitmentModel(
          id: 'c-future',
          userId: 'u-1',
          title: 'Future Bill',
          category: 'Telecom',
          categoryNameAr: 'اتصالات',
          categoryNameEn: 'Telecom',
          amount: 350.25,
          frequency: 'Monthly',
          startDate: inFiveDays,
          dueDate: inFiveDays,
          nextDueDate: inFiveDays,
          createdAt: today,
        ),
        CommitmentModel(
          id: 'c-late',
          userId: 'u-1',
          title: 'Overdue Bill',
          category: 'Housing',
          categoryNameAr: 'سكن',
          categoryNameEn: 'Housing',
          amount: 500.00,
          frequency: 'OneTime',
          startDate: yesterday,
          dueDate: yesterday,
          nextDueDate: yesterday,
          createdAt: yesterday,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            commitmentsProvider.overrideWith((ref) => _FixedCommitmentsNotifier(ref, items)),
          ],
          child: _localizedApp(const CommitmentsScreen(), locale: const Locale('en')),
        ),
      );
      await tester.pumpAndSettle();

      // Monthly sum: 1200.50 + 350.25 = 1550.75 (excludes OneTime 500.00)
      expect(find.text('1550.75 SAR'), findsOneWidget);
      expect(find.text('Upcoming (2)'), findsOneWidget);
      expect(find.text('Overdue (1)'), findsOneWidget);
    });
  });
}
