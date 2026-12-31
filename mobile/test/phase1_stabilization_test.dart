import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/config/api_config.dart';
import 'package:mobile/core/date/riyadh_date.dart';
import 'package:mobile/core/network/dio_client.dart';
import 'package:mobile/features/bank_parser/presentation/review_detected_transaction_screen.dart';
import 'package:mobile/features/bank_parser/sms_analysis.dart';
import 'package:mobile/features/bank_parser/sms_inbox.dart';
import 'package:mobile/features/budgets/presentation/budget_provider.dart';
import 'package:mobile/features/commitments/data/models/commitment_model.dart';
import 'package:mobile/features/commitments/presentation/commitments_provider.dart';
import 'package:mobile/features/home/data/models/dashboard_model.dart';
import 'package:mobile/features/home/presentation/dashboard_provider.dart';
import 'package:mobile/features/home/presentation/home_screen.dart';
import 'package:mobile/features/insights/data/models/ai_models.dart';
import 'package:mobile/features/insights/presentation/ai_providers.dart';
import 'package:mobile/features/insights/presentation/insights_screen.dart';
import 'package:mobile/features/insights/presentation/widgets/structured_ai_cards.dart';
import 'package:mobile/features/insights/services/ai_service.dart';
import 'package:mobile/features/transactions/data/models/transaction_model.dart';
import 'package:mobile/features/transactions/presentation/add_transaction_screen.dart';
import 'package:mobile/features/transactions/presentation/transaction_details_screen.dart';
import 'package:mobile/features/transactions/presentation/transactions_provider.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/shared/widgets/mizan_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  Widget wrapInNav({
    required Widget child,
    required Dio dio,
    Locale locale = const Locale('en'),
  }) {
    return ProviderScope(
      overrides: [dioProvider.overrideWithValue(dio)],
      child: MaterialApp(
        locale: locale,
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (ctx) => Scaffold(
            body: ElevatedButton(
              onPressed: () => Navigator.of(ctx).push(
                MaterialPageRoute<bool>(builder: (_) => child),
              ),
              child: const Text('OPEN'),
            ),
          ),
        ),
      ),
    );
  }

  void usePhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1000, 1900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  group('FIN-018 — Manual Draft Retry Stability, Edit Reset & 409 Handling', () {
    testWidgets('preserves exact referenceNumber and transactionDate across lost-reply retries, resets both on edit', (tester) async {
      usePhoneViewport(tester);

      var clock = DateTime.utc(2026, 3, 1, 9, 0, 0);
      var attempt = 0;
      final payloads = <Map<String, dynamic>>[];

      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              if (o.path == '/wallets') {
                return h.resolve(
                  Response(
                    requestOptions: o,
                    statusCode: 200,
                    data: [
                      {
                        'id': '00000000-0000-4000-8000-000000000001',
                        'name': 'Main',
                        'currentBalance': 1000.0,
                        'currency': 'SAR',
                      }
                    ],
                  ),
                );
              }
              if (o.path == '/categories') {
                return h.resolve(Response(requestOptions: o, statusCode: 200, data: []));
              }
              if (o.path == '/transactions' && o.method == 'POST') {
                attempt += 1;
                payloads.add(Map<String, dynamic>.from(o.data as Map));
                if (attempt <= 2) {
                  // Simulate lost response (timeout/network failure)
                  return h.reject(
                    DioException(
                      requestOptions: o,
                      type: DioExceptionType.receiveTimeout,
                    ),
                  );
                }
                return h.resolve(Response(requestOptions: o, statusCode: 200, data: {'id': 'saved'}));
              }
              return h.resolve(Response(requestOptions: o, statusCode: 200, data: []));
            },
          ),
        );

      await tester.pumpWidget(
        wrapInNav(
          child: AddTransactionScreen(nowProvider: () => clock),
          dio: dio,
        ),
      );
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), '120.50');
      await tester.enterText(find.byType(TextField).at(1), 'Synthetic Store');

      // Attempt 1 fails with lost response
      await tester.tap(find.byType(MizanButton));
      await tester.pumpAndSettle();
      expect(payloads.length, 1);

      // Advance clock by 2 minutes and retry SAME unedited draft
      clock = clock.add(const Duration(minutes: 2));
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(payloads.length, 2);

      // Both referenceNumber AND transactionDate MUST stay identical on retry
      expect(payloads[1]['referenceNumber'], payloads[0]['referenceNumber']);
      expect(payloads[1]['transactionDate'], payloads[0]['transactionDate']);

      // Now edit the draft amount and advance clock -> FIN-025 warns & asks
      // for explicit confirmation before allocating a fresh reference & date.
      clock = clock.add(const Duration(minutes: 3));
      await tester.enterText(find.byType(TextField).at(0), '125.00');
      await tester.pump();
      expect(find.textContaining('already be recorded'), findsOneWidget);
      await tester.tap(find.byType(MizanButton));
      await tester.pumpAndSettle();

      // Must NOT post silently while unconfirmed
      expect(payloads.length, 2);
      expect(find.byType(AlertDialog), findsOneWidget);

      // Only after explicit confirmation does it allocate a fresh reference & date
      await tester.tap(find.text('Confirm New Save'));
      await tester.pumpAndSettle();

      expect(payloads.length, 3);
      expect(payloads[2]['amount'], 125.0);
      expect(payloads[2]['referenceNumber'], isNot(payloads[0]['referenceNumber']));
      expect(payloads[2]['transactionDate'], isNot(payloads[0]['transactionDate']));
      expect(find.byType(AddTransactionScreen), findsNothing);
    });

    testWidgets('handles HTTP 409 Conflict cleanly without automatic resubmission', (tester) async {
      usePhoneViewport(tester);

      var postCount = 0;
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              if (o.path == '/wallets') {
                return h.resolve(
                  Response(
                    requestOptions: o,
                    statusCode: 200,
                    data: [
                      {
                        'id': '00000000-0000-4000-8000-000000000001',
                        'name': 'Main',
                        'currentBalance': 879.50,
                        'currency': 'SAR',
                      }
                    ],
                  ),
                );
              }
              if (o.path == '/categories') {
                return h.resolve(Response(requestOptions: o, statusCode: 200, data: []));
              }
              if (o.path == '/transactions' && o.method == 'POST') {
                postCount += 1;
                return h.reject(
                  DioException(
                    requestOptions: o,
                    response: Response(requestOptions: o, statusCode: 409),
                  ),
                );
              }
              return h.resolve(Response(requestOptions: o, statusCode: 200, data: []));
            },
          ),
        );

      await tester.pumpWidget(
        wrapInNav(child: const AddTransactionScreen(), dio: dio),
      );
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), '120.50');
      await tester.enterText(find.byType(TextField).at(1), 'Synthetic Store');
      await tester.tap(find.byType(MizanButton));
      await tester.pumpAndSettle();

      // Exactly 1 POST, NO automatic retry, Retry button hidden, Review Transactions shown
      expect(postCount, 1);
      expect(find.byType(AddTransactionScreen), findsOneWidget);
      expect(find.textContaining('409'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(find.text('Review Transactions'), findsOneWidget);

      // Tapping Save again in conflict state does NOT resend duplicate POST
      await tester.tap(find.byType(MizanButton), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(postCount, 1);
    });
  });

  group('FIN-019 — Commitment Dates Use Riyadh Calendar Day as UTC Midnight', () {
    test('serializes picked calendar days as exact UTC midnight without shifting to previous day', () {
      final marchFirstLocal = DateTime(2026, 3, 1);
      final janThirtyFirstLocal = DateTime(2026, 1, 31);

      expect(
        RiyadhDate.formatCalendarDayIsoUtc(marchFirstLocal),
        '2026-03-01T00:00:00.000Z',
      );
      expect(
        RiyadhDate.formatCalendarDayIsoUtc(janThirtyFirstLocal),
        '2026-01-31T00:00:00.000Z',
      );

      // 2026-02-28 21:30 UTC is already 2026-03-01 00:30 in Riyadh (+03:00)
      final riyadhNextDay = RiyadhDate.todayInRiyadh(
        now: DateTime.utc(2026, 2, 28, 21, 30),
      );
      expect(riyadhNextDay, DateTime.utc(2026, 3, 1));
    });

    test('CommitmentModel round-trips unmarked and Z-marked server dates without 3-hour drift', () {
      final model = CommitmentModel.fromJson({
        'id': 'c-1',
        'userId': 'u-1',
        'title': 'Synthetic Rent',
        'category': 'Housing',
        'amount': 2000,
        'frequency': 'Monthly',
        'startDate': '2026-01-31T00:00:00',
        'dueDate': '2026-03-01T00:00:00',
        'nextDueDate': '2026-03-01T00:00:00Z',
        'createdAt': '2026-01-31T00:00:00Z',
        'occurrences': [
          {
            'id': 'occ-1',
            'commitmentId': 'c-1',
            'expectedDate': '2026-03-01T00:00:00',
            'expectedAmount': 2000,
            'status': 'Pending',
          }
        ],
      });

      expect(model.startDate, DateTime.utc(2026, 1, 31));
      expect(model.dueDate, DateTime.utc(2026, 3, 1));
      expect(model.nextDueDate, DateTime.utc(2026, 3, 1));
      expect(model.occurrences.single.expectedDate, DateTime.utc(2026, 3, 1));
      expect(model.toJson()['dueDate'], '2026-03-01T00:00:00.000Z');
    });

    test('CommitmentsNotifier.addCommitment posts dueDate and startDate as UTC midnight for picked day', () async {
      final postedBodies = <Map<String, dynamic>>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              if (o.path == '/commitments' && o.method == 'POST') {
                postedBodies.add(Map<String, dynamic>.from(o.data as Map));
                return h.resolve(Response(requestOptions: o, statusCode: 200, data: {'id': 'c-1'}));
              }
              return h.resolve(Response(requestOptions: o, statusCode: 200, data: []));
            },
          ),
        );

      final container = ProviderContainer(
        overrides: [dioProvider.overrideWithValue(dio)],
      );
      addTearDown(container.dispose);

      await container.read(commitmentsProvider.notifier).addCommitment(
            title: 'Synthetic March Bill',
            category: 'Utilities',
            amount: 150.0,
            frequency: 'Monthly',
            dueDate: DateTime(2026, 3, 1),
            startDate: DateTime(2026, 1, 31),
          );

      expect(postedBodies.length, 1);
      expect(postedBodies.single['dueDate'], '2026-03-01T00:00:00.000Z');
      expect(postedBodies.single['startDate'], '2026-01-31T00:00:00.000Z');
    });
  });

  group('FIN-020 — Included Fee Decomposition & Ambiguity Stop', () {
    test('decomposes included fees without double-counting (EN & AR)', () {
      final enWithTwoSar = extractSms(
        'outgoing transfer of 205 SAR including fee 5 SAR',
        'SyntheticBank',
        1700000000001,
      )!;
      expect(enWithTwoSar['amount'], 200.0);
      expect(enWithTwoSar['amountMinor'], 20000);
      expect(enWithTwoSar['fee'], 5.0);
      expect(enWithTwoSar['feeMinor'], 500);
      expect(enWithTwoSar['totalDebitMinor'], 20500);
      expect(enWithTwoSar['feeIncluded'], isTrue);
      expect(enWithTwoSar['feeAmbiguous'], isFalse);

      final enSingleSar = extractSms(
        'outgoing transfer of 205 SAR including fee 5',
        'SyntheticBank',
        1700000000002,
      )!;
      expect(enSingleSar['amount'], 200.0);
      expect(enSingleSar['fee'], 5.0);
      expect(enSingleSar['totalDebitMinor'], 20500);
      expect(enSingleSar['feeIncluded'], isTrue);
      expect(enSingleSar['feeAmbiguous'], isFalse);

      final arInclusive = extractSms(
        'حوالة صادرة بمبلغ 205 ريال شاملة رسوم 5 ريال',
        'SyntheticBank',
        1700000000003,
      )!;
      expect(arInclusive['amount'], 200.0);
      expect(arInclusive['fee'], 5.0);
      expect(arInclusive['totalDebitMinor'], 20500);
      expect(arInclusive['feeIncluded'], isTrue);
      expect(arInclusive['feeAmbiguous'], isFalse);
    });

    test('flags ambiguous total/fee wording and stops silent approval', () {
      final ambiguousAr = extractSms(
        'إجمالي حوالة صادرة 205 ريال رسوم 5 ريال',
        'SyntheticBank',
        1700000000004,
      )!;
      expect(ambiguousAr['feeAmbiguous'], isTrue);

      final ambiguousEn = extractSms(
        'outgoing total transfer 205 SAR fee 5 SAR',
        'SyntheticBank',
        1700000000005,
      )!;
      expect(ambiguousEn['feeAmbiguous'], isTrue);

      final invalidInclusive = extractSms(
        'حوالة صادرة 5 ريال شاملة رسوم 10 ريال',
        'SyntheticBank',
        1700000000006,
      )!;
      expect(invalidInclusive['feeAmbiguous'], isTrue);
    });

    testWidgets('SmsInbox shows net+fee=205 for included fees and blocks approve on ambiguity until confirmed', (tester) async {
      usePhoneViewport(tester);
      FlutterSecureStorage.setMockInitialValues({'owner': 'u-fin020'});
      final detectedPayloads = <Map<String, dynamic>>[];

      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              if (o.path == '/messages/classify') {
                return h.resolve(
                  Response(requestOptions: o, statusCode: 200, data: {'kind': 'TRANSFER_OUT'}),
                );
              }
              if (o.path == '/transactions/detected') {
                detectedPayloads.add(Map<String, dynamic>.from(o.data as Map));
                return h.resolve(Response(requestOptions: o, statusCode: 200, data: {'id': 'ok'}));
              }
              return h.resolve(Response(requestOptions: o, statusCode: 200, data: []));
            },
          ),
        );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [dioProvider.overrideWithValue(dio)],
          child: const MaterialApp(home: SmsInbox()),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Inclusive fee -> net 200 + fee 5 = total 205 (never 210)
      await tester.enterText(
        find.byType(TextField).first,
        'حوالة صادرة بمبلغ 205 ريال شاملة رسوم 5 ريال',
      );
      await tester.tap(find.text('تحليل الرسالة'));
      await tester.pumpAndSettle();

      expect(find.text('إجمالي الخصم: 205.00 SAR'), findsOneWidget);
      await tester.tap(find.text('موافقة • تسجيل مصروف'));
      await tester.pumpAndSettle();
      expect(detectedPayloads.length, 1);
      expect(detectedPayloads.single['amount'], 200.0);
      expect(detectedPayloads.single['fee'], 5.0);

      // 2. Ambiguous wording -> approve button blocked until user explicitly confirms
      await tester.enterText(
        find.byType(TextField).first,
        'إجمالي حوالة صادرة 205 ريال رسوم 5 ريال',
      );
      await tester.tap(find.text('تحليل الرسالة'));
      await tester.pumpAndSettle();

      expect(find.textContaining('غموض في شمول الرسوم'), findsOneWidget);
      await tester.tap(find.text('موافقة • تسجيل مصروف'), warnIfMissed: false);
      await tester.pumpAndSettle();
      // Must NOT post while unconfirmed
      expect(detectedPayloads.length, 1);

      // After explicit review confirmation checkbox, approval succeeds
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.text('موافقة • تسجيل مصروف'));
      await tester.pumpAndSettle();
      expect(detectedPayloads.length, 2);
    });
  });

  group('FIN-022 — VAT-Inclusive Fees, Negation & Ambiguity Confirmation', () {
    test('keeps 200 + 5.75 = 205.75 when VAT/tax inclusion wording describes the fee (AR & EN)', () {
      const vatCases = <String>[
        'حوالة 200 ريال ورسوم 5.75 شاملة الضريبة',
        'حوالة صادرة بمبلغ 200 ريال رسوم 5.75 ريال شاملة الضريبة',
        'حوالة صادرة 200 ريال ورسوم 5.75 ريال شاملة 15% ضريبة القيمة المضافة',
        'Outgoing transfer SAR 200.00 fee SAR 5.75 including VAT',
        'Outgoing transfer SAR 200.00 fee SAR 5.75 (incl. 15% VAT)',
        'Outgoing transfer SAR 200.00 fee SAR 5.75 VAT inclusive',
      ];

      for (var i = 0; i < vatCases.length; i++) {
        final item = extractSms(vatCases[i], 'SyntheticBank', 1700000001000 + i)!;
        expect(item['amountMinor'], 20000, reason: vatCases[i]);
        expect(item['feeMinor'], 575, reason: vatCases[i]);
        expect(item['totalDebitMinor'], 20575, reason: vatCases[i]);
        expect(item['feeIncluded'], isFalse, reason: vatCases[i]);
        expect(item['feeAmbiguous'], isFalse, reason: vatCases[i]);
      }
    });

    test('decomposes 205 including fee 5 to 200 + 5 = 205 even when VAT wording also appears', () {
      const feeIncludedCases = <String>[
        'حوالة صادرة بمبلغ 205 ريال شامل رسوم 5',
        'حوالة صادرة بمبلغ 205 ريال شاملة الرسوم 5 ريال',
        'حوالة صادرة 205 ريال شاملة رسوم 5 ريال شاملة الضريبة',
        'Outgoing transfer 205 SAR including fee 5',
        'Outgoing transfer 205 SAR, fee 5 SAR included',
      ];

      for (var i = 0; i < feeIncludedCases.length; i++) {
        final item = extractSms(feeIncludedCases[i], 'SyntheticBank', 1700000002000 + i)!;
        expect(item['amountMinor'], 20000, reason: feeIncludedCases[i]);
        expect(item['feeMinor'], 500, reason: feeIncludedCases[i]);
        expect(item['totalDebitMinor'], 20500, reason: feeIncludedCases[i]);
        expect(item['feeIncluded'], isTrue, reason: feeIncludedCases[i]);
        expect(item['feeAmbiguous'], isFalse, reason: feeIncludedCases[i]);
      }
    });

    test('does not deduct fee on Arabic and English negated or additive phrasing', () {
      const negatedCases = <String>[
        'حوالة صادرة بمبلغ 200 ريال غير مشمولة الرسوم 5 ريال',
        'حوالة صادرة بمبلغ 200 ريال غير شامل الرسوم 5 ريال',
        'حوالة صادرة بمبلغ 200 ريال لا تشمل الرسوم 5 ريال',
        'حوالة صادرة بمبلغ 200 ريال، رسوم 5 ريال غير مشمولة',
        'Outgoing transfer SAR 200.00 not including fee SAR 5.00',
        'Outgoing transfer SAR 200.00, fee SAR 5.00 not included',
        'Outgoing transfer SAR 200.00 excluding fee SAR 5.00',
      ];

      for (var i = 0; i < negatedCases.length; i++) {
        final item = extractSms(negatedCases[i], 'SyntheticBank', 1700000003000 + i)!;
        expect(item['amountMinor'], 20000, reason: negatedCases[i]);
        expect(item['feeMinor'], 500, reason: negatedCases[i]);
        expect(item['totalDebitMinor'], 20500, reason: negatedCases[i]);
        expect(item['feeIncluded'], isFalse, reason: negatedCases[i]);
        expect(item['feeAmbiguous'], isFalse, reason: negatedCases[i]);
      }
    });

    test('flags unqualified inclusive wording and conflicting cues as ambiguous without silent deduction', () {
      const ambiguousCases = <String>[
        'حوالة صادرة 205 ريال شاملة، رسوم 5 ريال',
        'Outgoing transfer 205 SAR inclusive, fee 5 SAR',
        'حوالة صادرة 205 ريال شاملة الرسوم بالإضافة لرسوم 5 ريال',
      ];

      for (var i = 0; i < ambiguousCases.length; i++) {
        final item = extractSms(ambiguousCases[i], 'SyntheticBank', 1700000004000 + i)!;
        expect(item['amountMinor'], 20500, reason: ambiguousCases[i]);
        expect(item['feeMinor'], 500, reason: ambiguousCases[i]);
        expect(item['feeIncluded'], isFalse, reason: ambiguousCases[i]);
        expect(item['feeAmbiguous'], isTrue, reason: ambiguousCases[i]);
      }
    });

    testWidgets('SmsInbox shows 205.75 for VAT-inclusive fee and requires confirmation for ambiguous inclusive text', (tester) async {
      usePhoneViewport(tester);
      FlutterSecureStorage.setMockInitialValues({'owner': 'u-fin022'});
      final detectedPayloads = <Map<String, dynamic>>[];

      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              if (o.path == '/messages/classify') {
                return h.resolve(
                  Response(requestOptions: o, statusCode: 200, data: {'kind': 'TRANSFER_OUT'}),
                );
              }
              if (o.path == '/transactions/detected') {
                detectedPayloads.add(Map<String, dynamic>.from(o.data as Map));
                return h.resolve(Response(requestOptions: o, statusCode: 200, data: {'id': 'ok'}));
              }
              return h.resolve(Response(requestOptions: o, statusCode: 200, data: []));
            },
          ),
        );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [dioProvider.overrideWithValue(dio)],
          child: const MaterialApp(home: SmsInbox()),
        ),
      );
      await tester.pumpAndSettle();

      // 1. VAT-inclusive fee -> 200.00 + 5.75 = 205.75 (never falsely marked included)
      await tester.enterText(
        find.byType(TextField).first,
        'حوالة 200 ريال ورسوم 5.75 شاملة الضريبة',
      );
      await tester.tap(find.text('تحليل الرسالة'));
      await tester.pumpAndSettle();

      expect(find.text('إجمالي الخصم: 205.75 SAR'), findsOneWidget);
      expect(find.textContaining('الرسوم مشمولة في إجمالي الرسالة'), findsNothing);
      await tester.tap(find.text('موافقة • تسجيل مصروف'));
      await tester.pumpAndSettle();
      expect(detectedPayloads.length, 1);
      expect(detectedPayloads.single['amount'], 200.0);
      expect(detectedPayloads.single['fee'], 5.75);

      // 2. Unqualified inclusive text -> stops for explicit confirmation
      await tester.enterText(
        find.byType(TextField).first,
        'حوالة صادرة 205 ريال شاملة، رسوم 5 ريال',
      );
      await tester.tap(find.text('تحليل الرسالة'));
      await tester.pumpAndSettle();

      expect(find.textContaining('غموض في شمول الرسوم'), findsOneWidget);
      await tester.tap(find.text('موافقة • تسجيل مصروف'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(detectedPayloads.length, 1);

      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.text('موافقة • تسجيل مصروف'));
      await tester.pumpAndSettle();
      expect(detectedPayloads.length, 2);
    });
  });

  group('FIN-021 — No Saveable Demo Transaction Without Data', () {
    testWidgets('ReviewDetectedTransactionScreen(transaction: null) renders empty state with no save button and zero API calls', (tester) async {
      final calls = <RequestOptions>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              calls.add(o);
              h.resolve(Response(requestOptions: o, statusCode: 200, data: []));
            },
          ),
        );

      for (final locale in [const Locale('ar'), const Locale('en')]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [dioProvider.overrideWithValue(dio)],
            child: MaterialApp(
              locale: locale,
              supportedLocales: const [Locale('ar'), Locale('en')],
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: const ReviewDetectedTransactionScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('AL RAJHI BANK LEASING'), findsNothing);
        expect(find.textContaining('1250'), findsNothing);
        expect(find.text('تأكيد وحفظ العملية'), findsNothing);
        expect(find.text('Confirm & Save Transaction'), findsNothing);
        expect(calls, isEmpty);
      }
    });
  });

  group('FIN-023 — Spending Chart Total Across All Categories', () {
    DashboardModel buildBoard(
      List<CategorySpendingModel> categories, {
      List<TransactionModel> recent = const [],
    }) {
      return DashboardModel(
        currentBalance: 1000,
        spentToday: 0,
        dailyLimit: 0,
        expectedTomorrow: 0,
        budgetHealth: 'Safe',
        recentTransactions: recent,
        spendingByCategory: categories,
        aiInsightAr: '',
        aiInsightEn: '',
      );
    }

    CategorySpendingModel makeCat(String name, double amount, double pct) {
      return CategorySpendingModel(
        categoryNameAr: name,
        categoryNameEn: name,
        icon: 'category',
        colorHex: '#3B82F6',
        spentAmount: amount,
        percentage: pct,
      );
    }

    testWidgets('displays full 600.00 total across all six categories returned by server', (tester) async {
      usePhoneViewport(tester);
      final sixCategories = [
        for (final name in ['Cat1', 'Cat2', 'Cat3', 'Cat4', 'Cat5', 'Cat6'])
          makeCat(name, 100.0, 100 / 6),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dashboardProvider.overrideWith((ref) async => buildBoard(sixCategories)),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            supportedLocales: [Locale('ar'), Locale('en')],
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('600.00'), findsOneWidget);
      expect(find.text('500.00'), findsNothing);
      expect(find.text('Cat6'), findsOneWidget);
    });

    testWidgets('reconstructs omitted share instead of showing partial 500.00 when only top 5 of 6 arrive', (tester) async {
      usePhoneViewport(tester);
      final fiveOfSix = [
        for (final name in ['A', 'B', 'C', 'D', 'E']) makeCat(name, 100.0, 100 / 6),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dashboardProvider.overrideWith((ref) async => buildBoard(fiveOfSix)),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            supportedLocales: [Locale('ar'), Locale('en')],
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('500.00'), findsNothing);
      expect(find.text('600.00'), findsOneWidget);
      expect(find.text('Other'), findsOneWidget);
    });
  });

  group('FIN-024 — Riyadh Timezone Display for Transactions', () {
    test('parses Z-marked and unmarked server UTC timestamps into exact Riyadh date and time', () {
      for (final raw in ['2027-02-28T22:30:00Z', '2027-02-28T22:30:00']) {
        final instant = RiyadhDate.parseUtcInstant(raw);
        expect(RiyadhDate.formatRiyadhDate(instant), '2027-03-01', reason: raw);
        expect(RiyadhDate.formatRiyadhTime(instant), '01:30', reason: raw);
        expect(RiyadhDate.formatRiyadhDateTime(instant), '2027-03-01 01:30', reason: raw);
      }

      final tx = TransactionModel.fromJson({
        'id': 'tx-utc-unmarked',
        'walletId': 'w-1',
        'transactionType': TransactionTypeCode.purchase,
        'amount': 25.0,
        'merchant': 'Synthetic Night Shop',
        'transactionDate': '2027-02-28T22:30:00',
      });
      expect(RiyadhDate.formatRiyadhDate(tx.transactionDate), '2027-03-01');
      expect(RiyadhDate.formatRiyadhTime(tx.transactionDate), '01:30');
    });

    testWidgets('HomeScreen and TransactionDetailsScreen display Riyadh date and time (01:30 on 2027-03-01)', (tester) async {
      usePhoneViewport(tester);
      final lateUtcTx = TransactionModel(
        id: 'tx-riyadh-1',
        walletId: 'w-1',
        transactionType: TransactionTypeCode.purchase,
        amount: 10.0,
        merchant: 'Synthetic Shop',
        transactionDate: DateTime.parse('2027-02-28T22:30:00Z'),
      );

      final board = DashboardModel(
        currentBalance: 500,
        spentToday: 10,
        dailyLimit: 100,
        expectedTomorrow: 90,
        budgetHealth: 'Safe',
        recentTransactions: [lateUtcTx],
        spendingByCategory: const [],
        aiInsightAr: '',
        aiInsightEn: '',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [dashboardProvider.overrideWith((ref) async => board)],
          child: const MaterialApp(
            locale: Locale('en'),
            supportedLocales: [Locale('ar'), Locale('en')],
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('22:30'), findsNothing);
      expect(find.text('01:30'), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [transactionsProvider.overrideWith((ref) async => [lateUtcTx])],
          child: const MaterialApp(
            locale: Locale('en'),
            supportedLocales: [Locale('ar'), Locale('en')],
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: TransactionDetailsScreen(transactionId: 'tx-riyadh-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2027-02-28'), findsNothing);
      expect(find.text('2027-03-01 01:30'), findsOneWidget);
    });
  });

  group('SEC-18 — Security Code & Secret Number SMS Exclusions', () {
    test('ignores Arabic and English security-code messages while keeping real purchases', () {
      const blockedCodes = <String>[
        'Your security code is 482913 for purchase SAR 50.00',
        'Your code is 482913 for purchase SAR 50.00',
        'الرقم السري المؤقت 482913 لعملية شراء 50 ريال',
        'كلمة السر 991204 لعملية شراء 75 ريال',
        'رقم سري 112233 لتحويل مبلغ 100 ريال',
        'Secret number 774120 for transfer SAR 120.00',
        'Authentication code 551029 for purchase SAR 40.00',
        'Do not share 123456 purchase SAR 90.00',
        'CVV 419 for online purchase SAR 30.00',
      ];

      for (var i = 0; i < blockedCodes.length; i++) {
        expect(
          extractSms(blockedCodes[i], 'SyntheticBank', 1700000009000 + i),
          isNull,
          reason: blockedCodes[i],
        );
      }

      final legit = extractSms(
        'شراء بمبلغ 50 ريال لدى متجر اختباري',
        'SyntheticBank',
        1700000009999,
      );
      expect(legit, isNotNull);
      expect(legit!['amountMinor'], 5000);
      expect(legit['kind'], 'PURCHASE');
    });
  });

  group('1.17 Stabilization Edge Cases — Legacy 21:00 Dates & Frozen Retry Payload', () {
    test('CommitmentModel resolves legacy unmarked 21:00 UTC nextDueDate to the next Riyadh day', () {
      final mar1Legacy = CommitmentModel.fromJson({
        'id': 'c-legacy-1',
        'title': 'Legacy March 1 Bill',
        'nextDueDate': '2027-02-28T21:00:00',
        'dueDate': '2027-02-28T21:00:00Z',
      });
      expect(RiyadhDate.formatIsoDateOnly(mar1Legacy.nextDueDate), '2027-03-01');
      expect(RiyadhDate.formatIsoDateOnly(mar1Legacy.dueDate), '2027-03-01');

      final jan1Legacy = CommitmentModel.fromJson({
        'id': 'c-legacy-2',
        'title': 'Legacy New Year Bill',
        'nextDueDate': '2027-12-31T21:00:00',
      });
      expect(RiyadhDate.formatIsoDateOnly(jan1Legacy.nextDueDate), '2028-01-01');

      final newFormat = CommitmentModel.fromJson({
        'id': 'c-new-1',
        'title': 'New Format Bill',
        'nextDueDate': '2027-03-01T00:00:00',
      });
      expect(RiyadhDate.formatIsoDateOnly(newFormat.nextDueDate), '2027-03-01');
    });

    testWidgets('AddTransactionScreen freezes full POST body on lost-reply retry even if /categories fails later', (tester) async {
      usePhoneViewport(tester);
      final postedBodies = <Map<String, dynamic>>[];
      var failPostOnce = true;
      var categoriesDown = false;

      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              if (o.path == '/wallets') {
                return h.resolve(
                  Response(requestOptions: o, statusCode: 200, data: [{'id': 'w-1'}]),
                );
              }
              if (o.path == '/categories') {
                if (categoriesDown) {
                  return h.reject(DioException(requestOptions: o));
                }
                return h.resolve(
                  Response(requestOptions: o, statusCode: 200, data: [{'id': 'c-food', 'key': 'food'}]),
                );
              }
              if (o.path == '/transactions' && o.method == 'POST') {
                postedBodies.add(Map<String, dynamic>.from(o.data as Map));
                if (failPostOnce) {
                  failPostOnce = false;
                  return h.reject(
                    DioException(requestOptions: o, type: DioExceptionType.receiveTimeout),
                  );
                }
                return h.resolve(Response(requestOptions: o, statusCode: 201, data: {'id': 'tx-1'}));
              }
              return h.resolve(Response(requestOptions: o, statusCode: 200, data: []));
            },
          ),
        );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [dioProvider.overrideWithValue(dio)],
          child: const MaterialApp(
            locale: Locale('en'),
            supportedLocales: [Locale('ar'), Locale('en')],
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: AddTransactionScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), '120.50');
      await tester.enterText(find.byType(TextField).at(1), 'Synthetic Shop');
      final saveBtn = find.text('Save');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(postedBodies.length, 1);
      expect(postedBodies.first['categoryId'], 'c-food');

      // Simulate /categories becoming unavailable before retry.
      categoriesDown = true;
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(postedBodies.length, 2);
      expect(postedBodies[1], equals(postedBodies[0]));
    });
  });

  group('FIN-004 — No Invented Figures Across Insights, Advisor, Incomplete Responses & Budgets', () {
    (MizanAiService, List<RequestOptions>) makeRefusingAiService() {
      final sent = <RequestOptions>[];
      final dio = Dio(BaseOptions(baseUrl: ApiConfig.baseUrl))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              sent.add(o);
              h.reject(DioException(requestOptions: o));
            },
          ),
        );
      return (MizanAiService(dio: dio), sent);
    }

    test('MizanAiService targets /api/analysis/summary (never /api/api/...) and throws on failure', () async {
      final (service, sent) = makeRefusingAiService();

      await expectLater(service.getAnalysisSummary(), throwsA(isA<DioException>()));
      expect(sent.single.uri.path, '/api/analysis/summary');

      await expectLater(service.simulateWhatIf('MajorPurchase', 4500), throwsA(isA<DioException>()));
      expect(sent.last.uri.path, '/api/scenarios/what-if');

      await expectLater(service.calculateLoanScenario(loanAmount: 50000), throwsA(isA<DioException>()));
      expect(sent.last.uri.path, '/api/scenarios/loan');

      await expectLater(service.optimizeBudget('Balanced'), throwsA(isA<DioException>()));
      expect(sent.last.uri.path, '/api/analysis/optimize-budget');

      await expectLater(service.sendChatMessage('test'), throwsA(isA<DioException>()));
      expect(sent.last.uri.path, '/api/ai/chat');
    });

    test('aiServiceProvider uses shared dioProvider (authenticated client)', () async {
      final sent = <RequestOptions>[];
      final dio = Dio(BaseOptions(baseUrl: ApiConfig.baseUrl))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              sent.add(o);
              h.reject(DioException(requestOptions: o));
            },
          ),
        );
      final container = ProviderContainer(
        overrides: [dioProvider.overrideWithValue(dio)],
      );
      addTearDown(container.dispose);

      await expectLater(
        container.read(aiServiceProvider).getAnalysisSummary(),
        throwsA(isA<DioException>()),
      );
      expect(sent.single.uri.path, '/api/analysis/summary');
    });

    test('incomplete server responses throw FormatException instead of substituting invented numbers', () {
      expect(() => AnalysisSummaryModel.fromJson({}), throwsFormatException);
      expect(() => FinancialHealthModel.fromJson({}), throwsFormatException);
      expect(() => FinancialForecastModel.fromJson({}), throwsFormatException);
      expect(() => LoanScenarioResultModel.fromJson({}), throwsFormatException);
      expect(() => WhatIfResultModel.fromJson({}), throwsFormatException);
      expect(() => BudgetOptimizationModel.fromJson({}), throwsFormatException);
      expect(() => AIChatMessageModel.fromJson({}), throwsFormatException);
    });

    test('advisor greeting holds no invented live balance cards and sendMessage records unavailability on error', () async {
      final (service, _) = makeRefusingAiService();
      final container = ProviderContainer(
        overrides: [aiServiceProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      final initial = container.read(aiChatProvider);
      expect(
        [for (final m in initial.messages) for (final c in m.cards) c.data],
        isEmpty,
      );

      await container.read(aiChatProvider.notifier).sendMessage('How is my budget?', language: 'en');
      final afterError = container.read(aiChatProvider);
      expect(afterError.errorMessage, isNotNull);
      expect(afterError.messages.where((m) => m.role == 'assistant').length, 1); // greeting only, no fake reply
    });

    testWidgets('InsightsScreen shows explicit unavailable state with zero invented figures on failure', (tester) async {
      usePhoneViewport(tester);
      final (service, _) = makeRefusingAiService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [aiServiceProvider.overrideWithValue(service)],
          child: const MaterialApp(
            locale: Locale('en'),
            supportedLocales: [Locale('ar'), Locale('en')],
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: InsightsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('currently unavailable'), findsOneWidget);
      expect(find.textContaining('78'), findsNothing);
      expect(find.textContaining('14,500'), findsNothing);
      expect(find.textContaining('14500'), findsNothing);
      expect(find.textContaining('6,960.45'), findsNothing);
      expect(find.textContaining('120 - 165'), findsNothing);
    });

    testWidgets('StructuredAICardWidget renders unavailable notice instead of fallback numbers on empty data', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: StructuredAICardWidget(
              card: StructuredAICardModel(
                cardType: 'MoneySummaryCard',
                titleAr: 'ملخص',
                titleEn: 'Summary',
                data: const {},
              ),
            ),
          ),
        ),
      );

      expect(find.textContaining('unavailable'), findsOneWidget);
      expect(find.textContaining('5000'), findsNothing);
      expect(find.textContaining('2700'), findsNothing);
      expect(find.textContaining('1800'), findsNothing);
    });

    test('budgetsProvider surfaces errors instead of returning hardcoded mock budgets', () async {
      final dio = Dio(BaseOptions(baseUrl: ApiConfig.baseUrl))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) => h.reject(DioException(requestOptions: o)),
          ),
        );
      final container = ProviderContainer(
        overrides: [dioProvider.overrideWithValue(dio)],
      );
      addTearDown(container.dispose);

      await expectLater(
        container.read(budgetsProvider.future),
        throwsA(isA<DioException>()),
      );
    });
  });

  group('FIN-025 — Prevent Editing Unconfirmed Draft & Silent Double Debit', () {
    testWidgets('changing category after lost reply warns immediately and blocks silent second debit', (tester) async {
      usePhoneViewport(tester);
      var balance = 1000.0;
      var lostReplies = 1;
      final postedRefs = <String>[];

      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              if (o.path == '/wallets') {
                return h.resolve(Response(requestOptions: o, statusCode: 200, data: [{'id': 'w-1', 'currentBalance': balance}]));
              }
              if (o.path == '/categories') {
                return h.resolve(Response(requestOptions: o, statusCode: 200, data: [
                  {'id': 'c-food', 'key': 'food'},
                  {'id': 'c-transport', 'key': 'transport'},
                ]));
              }
              if (o.path == '/transactions' && o.method == 'POST') {
                final data = o.data as Map<String, dynamic>;
                final ref = data['referenceNumber'] as String;
                if (!postedRefs.contains(ref)) {
                  postedRefs.add(ref);
                  balance -= (data['amount'] as num).toDouble();
                }
                if (lostReplies > 0) {
                  lostReplies--;
                  return h.reject(DioException(requestOptions: o, type: DioExceptionType.receiveTimeout));
                }
                return h.resolve(Response(requestOptions: o, statusCode: 200, data: {'id': 'ok'}));
              }
              return h.resolve(Response(requestOptions: o, statusCode: 200, data: []));
            },
          ),
        );

      await tester.pumpWidget(
        wrapInNav(child: const AddTransactionScreen(), dio: dio),
      );
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), '120.50');
      await tester.enterText(find.byType(TextField).at(1), 'Synthetic Shop');
      await tester.tap(find.byType(MizanButton));
      await tester.pumpAndSettle();

      expect(balance, 879.5);
      expect(postedRefs.length, 1);

      // Tap another category after lost reply -> warning appears immediately
      await tester.ensureVisible(find.text('Transport'));
      await tester.tap(find.text('Transport'));
      await tester.pumpAndSettle();
      expect(find.textContaining('already be recorded'), findsOneWidget);

      // Pressing Save MUST NOT silently debit a second time; must open confirmation AlertDialog
      await tester.ensureVisible(find.byType(MizanButton));
      await tester.tap(find.byType(MizanButton));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(balance, 879.5);
      expect(postedRefs.length, 1);

      // Choosing Review Transactions exits without a second debit
      await tester.tap(find.text('Review Transactions').last);
      await tester.pumpAndSettle();
      expect(balance, 879.5);
      expect(postedRefs.length, 1);
      expect(find.byType(AddTransactionScreen), findsNothing);
    });
  });

  group('FIN-022 Combined VAT & Fee Inclusive Wording', () {
    test('decomposes 205 including VAT and fee 5 to 200 + 5 = 205 (AR & EN)', () {
      const combinedInclusiveCases = <String>[
        'حوالة صادرة بمبلغ 205 ريال شاملة الضريبة والرسوم 5 ريال',
        'حوالة صادرة بمبلغ 205 ريال شاملة ضريبة القيمة المضافة والرسوم 5 ريال',
        'حوالة صادرة بمبلغ 205 ريال شاملة الرسوم والضريبة 5 ريال',
        'Outgoing transfer SAR 205.00 including VAT and fee SAR 5.00',
        'Outgoing transfer SAR 205.00 including fee and VAT SAR 5.00',
        'Outgoing transfer SAR 205.00 incl. tax & transfer fee SAR 5.00',
      ];

      for (var i = 0; i < combinedInclusiveCases.length; i++) {
        final item = extractSms(combinedInclusiveCases[i], 'SyntheticBank', 1700000010000 + i)!;
        expect(item['amountMinor'], 20000, reason: combinedInclusiveCases[i]);
        expect(item['feeMinor'], 500, reason: combinedInclusiveCases[i]);
        expect(item['totalDebitMinor'], 20500, reason: combinedInclusiveCases[i]);
        expect(item['feeIncluded'], isTrue, reason: combinedInclusiveCases[i]);
        expect(item['feeAmbiguous'], isFalse, reason: combinedInclusiveCases[i]);
      }
    });

    test('keeps 200 + 5 = 205 additive when combined VAT and fee wording is negated (AR & EN)', () {
      const combinedNegatedCases = <String>[
        'حوالة صادرة بمبلغ 200 ريال غير شاملة الضريبة والرسوم 5 ريال',
        'Outgoing transfer SAR 200.00 excluding VAT and fee SAR 5.00',
        'Outgoing transfer SAR 200.00 not including VAT and fee SAR 5.00',
      ];

      for (var i = 0; i < combinedNegatedCases.length; i++) {
        final item = extractSms(combinedNegatedCases[i], 'SyntheticBank', 1700000011000 + i)!;
        expect(item['amountMinor'], 20000, reason: combinedNegatedCases[i]);
        expect(item['feeMinor'], 500, reason: combinedNegatedCases[i]);
        expect(item['totalDebitMinor'], 20500, reason: combinedNegatedCases[i]);
        expect(item['feeIncluded'], isFalse, reason: combinedNegatedCases[i]);
        expect(item['feeAmbiguous'], isFalse, reason: combinedNegatedCases[i]);
      }
    });
  });
}
