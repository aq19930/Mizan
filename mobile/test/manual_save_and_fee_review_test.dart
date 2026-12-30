import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/network/dio_client.dart';
import 'package:mobile/features/bank_parser/data/models/field_confidence.dart';
import 'package:mobile/features/bank_parser/data/models/parsed_bank_transaction.dart';
import 'package:mobile/features/bank_parser/presentation/review_detected_transaction_screen.dart';
import 'package:mobile/features/bank_parser/sms_analysis.dart';
import 'package:mobile/features/bank_parser/sms_inbox.dart';
import 'package:mobile/features/commitments/presentation/commitments_provider.dart';
import 'package:mobile/features/transactions/data/models/transaction_model.dart';
import 'package:mobile/features/transactions/presentation/add_transaction_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/shared/widgets/mizan_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  Widget wrapScreen({
    required Widget child,
    required Dio dio,
    Locale locale = const Locale('ar'),
    List<Override> extraOverrides = const [],
  }) {
    return ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        ...extraOverrides,
      ],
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
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(ctx).push(
                  MaterialPageRoute<bool>(builder: (_) => child),
                ),
                child: const Text('OPEN_TARGET'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  group('Task 1.14 — Manual Transaction Save (AddTransactionScreen)', () {
    void usePhoneViewport(WidgetTester tester) {
      tester.view.physicalSize = const Size(1000, 1900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    testWidgets('validates inputs before calling API', (tester) async {
      usePhoneViewport(tester);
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

      await tester.pumpWidget(
        wrapScreen(child: const AddTransactionScreen(), dio: dio, locale: const Locale('en')),
      );
      await tester.tap(find.text('OPEN_TARGET'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(calls, isEmpty);
      expect(find.textContaining('valid amount'), findsOneWidget);
      expect(find.byType(AddTransactionScreen), findsOneWidget);
    });

    testWidgets('persists through API, waits for response, prevents duplicate submit, and closes on success', (tester) async {
      usePhoneViewport(tester);
      final postCompleter = Completer<void>();
      final postBodies = <Map<String, dynamic>>[];

      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) async {
              if (o.path == '/wallets') {
                return h.resolve(
                  Response(
                    requestOptions: o,
                    statusCode: 200,
                    data: [
                      {
                        'id': '00000000-0000-4000-8000-000000000001',
                        'name': 'Main Wallet',
                        'currentBalance': 5000.0,
                        'currency': 'SAR',
                      }
                    ],
                  ),
                );
              }
              if (o.path == '/categories') {
                return h.resolve(
                  Response(
                    requestOptions: o,
                    statusCode: 200,
                    data: [
                      {
                        'id': '00000000-0000-4000-8000-000000000010',
                        'key': 'food',
                        'nameAr': 'مطاعم',
                        'nameEn': 'Food',
                      }
                    ],
                  ),
                );
              }
              if (o.path == '/transactions' && o.method == 'POST') {
                postBodies.add(Map<String, dynamic>.from(o.data as Map));
                await postCompleter.future;
                return h.resolve(
                  Response(
                    requestOptions: o,
                    statusCode: 200,
                    data: {
                      'id': '00000000-0000-4000-8000-000000000099',
                      'walletId': '00000000-0000-4000-8000-000000000001',
                      'transactionType': TransactionTypeCode.purchase,
                      'amount': 42.75,
                      'currency': 'SAR',
                      'merchant': 'Synthetic Cafe',
                      'direction': 'OUT',
                      'transactionDate': DateTime.utc(2026, 1, 15).toIso8601String(),
                    },
                  ),
                );
              }
              return h.resolve(Response(requestOptions: o, statusCode: 200, data: []));
            },
          ),
        );

      await tester.pumpWidget(
        wrapScreen(child: const AddTransactionScreen(), dio: dio, locale: const Locale('en')),
      );
      await tester.tap(find.text('OPEN_TARGET'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), '42.75');
      await tester.enterText(find.byType(TextField).at(1), 'Synthetic Cafe');

      // Double-tap Save rapidly while first request is still in-flight
      await tester.tap(find.byType(MizanButton));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(MizanButton), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 50));

      // Screen MUST still be open waiting for API response, and only 1 POST sent
      expect(find.byType(AddTransactionScreen), findsOneWidget);
      expect(postBodies.length, 1);
      expect(postBodies.single['walletId'], '00000000-0000-4000-8000-000000000001');
      expect(postBodies.single['categoryId'], '00000000-0000-4000-8000-000000000010');
      expect(postBodies.single['amount'], 42.75);
      expect(postBodies.single['transactionType'], TransactionTypeCode.purchase);
      expect(postBodies.single['merchant'], 'Synthetic Cafe');

      // Complete API response -> screen closes
      postCompleter.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AddTransactionScreen), findsNothing);
    });

    testWidgets('preserves entered values on API failure and retries cleanly', (tester) async {
      usePhoneViewport(tester);
      var failOnce = true;
      final postRefs = <String?>[];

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
                        'name': 'Main Wallet',
                        'currentBalance': 5000.0,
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
                postRefs.add((o.data as Map)['referenceNumber']?.toString());
                if (failOnce) {
                  failOnce = false;
                  return h.reject(
                    DioException(
                      requestOptions: o,
                      response: Response(requestOptions: o, statusCode: 503),
                    ),
                  );
                }
                return h.resolve(Response(requestOptions: o, statusCode: 200, data: {'id': 'ok'}));
              }
              return h.resolve(Response(requestOptions: o, statusCode: 200, data: []));
            },
          ),
        );

      await tester.pumpWidget(
        wrapScreen(child: const AddTransactionScreen(), dio: dio, locale: const Locale('en')),
      );
      await tester.tap(find.text('OPEN_TARGET'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), '120.50');
      await tester.enterText(find.byType(TextField).at(1), 'Synthetic Grocery');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Must remain open with inputs preserved and Retry visible
      expect(find.byType(AddTransactionScreen), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('120.50'), findsOneWidget);
      expect(find.text('Synthetic Grocery'), findsOneWidget);

      // Tap Retry -> succeeds with same draft referenceNumber and closes
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(postRefs.length, 2);
      expect(postRefs[0], postRefs[1]);
      expect(find.byType(AddTransactionScreen), findsNothing);
    });
  });

  group('Task 1.14 — SMS & Detected Transaction Fee Preservation & Retry Hash', () {
    test('extractSms extracts principal amount and fee accurately without raw body leakage', () {
      final parsed = extractSms(
        'حوالة صادرة بمبلغ 200.00 ريال رسوم 5.75 ريال الرصيد 3000.00 ريال',
        'SyntheticBank',
        1700000000000,
      )!;
      expect(parsed['amount'], 200.00);
      expect(parsed['amountMinor'], 20000);
      expect(parsed['fee'], 5.75);
      expect(parsed['feeMinor'], 575);
      expect(parsed['currency'], 'SAR');
      expect(parsed['direction'], 'OUT');
      expect(parsed['kind'], 'TRANSFER_OUT');
      expect(parsed.containsKey('rawMessage'), isFalse);
    });

    testWidgets('SmsInbox preserves extracted fee, retries with same messageHash, and creates nothing on reject', (tester) async {
      tester.view.physicalSize = const Size(1000, 1900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      FlutterSecureStorage.setMockInitialValues({'owner': 'u-fee'});
      var failFirstApprove = true;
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
                if (failFirstApprove) {
                  failFirstApprove = false;
                  return h.reject(DioException(requestOptions: o));
                }
                return h.resolve(Response(requestOptions: o, statusCode: 200, data: {'id': 'tx-1'}));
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

      await tester.enterText(
        find.byType(TextField).first,
        'حوالة صادرة بمبلغ 200.00 ريال رسوم 5.75 ريال',
      );
      await tester.tap(find.text('تحليل الرسالة'));
      await tester.pumpAndSettle();

      // Verify fee & total debit are shown before approval
      expect(find.text('إجمالي الخصم: 205.75 SAR'), findsOneWidget);

      // First approve fails -> item stays pending in queue with same hash
      await tester.tap(find.text('موافقة • تسجيل مصروف'));
      await tester.pumpAndSettle();
      expect(find.text('بانتظار موافقتك (1)'), findsOneWidget);
      expect(detectedPayloads.length, 1);
      expect(detectedPayloads[0]['amount'], 200.0);
      expect(detectedPayloads[0]['fee'], 5.75);

      // Retry approve -> succeeds with the EXACT same messageHash and fee
      await tester.tap(find.text('موافقة • تسجيل مصروف'));
      await tester.pumpAndSettle();
      expect(detectedPayloads.length, 2);
      expect(detectedPayloads[1]['messageHash'], detectedPayloads[0]['messageHash']);
      expect(detectedPayloads[1]['fee'], 5.75);
      expect(find.text('بانتظار موافقتك (0)'), findsOneWidget);
    });

    testWidgets('ReviewDetectedTransactionScreen lets user edit fee/amount, sends no rawMessage, and creates nothing on dismiss', (tester) async {
      tester.view.physicalSize = const Size(1000, 1900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final detectedCalls = <Map<String, dynamic>>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              if (o.path == '/transactions/detected') {
                detectedCalls.add(Map<String, dynamic>.from(o.data as Map));
              }
              return h.resolve(Response(requestOptions: o, statusCode: 200, data: []));
            },
          ),
        );

      final syntheticTx = ParsedBankTransactionDto(
        bank: 'SyntheticBank',
        transactionType: 'LOCAL_TRANSFER',
        amount: 300.00,
        fee: 5.75,
        merchant: 'Synthetic Beneficiary',
        transactionDate: DateTime.utc(2026, 1, 15, 9, 0),
        category: 'Transfer',
        confidence: const FieldConfidence(
          overall: 0.95,
          amount: 1.0,
          merchant: 0.9,
          date: 0.95,
          transactionType: 0.95,
        ),
        messageHash: 'synthetic-stable-hash-001',
        rawMessagePreserved: 'SECRET_RAW_SMS_DO_NOT_SEND',
      );

      // 1. Dismiss creates zero transactions
      await tester.pumpWidget(
        wrapScreen(
          child: ReviewDetectedTransactionScreen(transaction: syntheticTx),
          dio: dio,
          locale: const Locale('en'),
          extraOverrides: [
            commitmentsProvider.overrideWith((ref) => _EmptyCommitmentsNotifier(ref)),
          ],
        ),
      );
      await tester.tap(find.text('OPEN_TARGET'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Dismiss'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();
      expect(detectedCalls, isEmpty);

      // 2. Reopen, edit fee from 5.75 to 6.50, approve -> preserves hash & edited fee, never sends rawMessage
      await tester.tap(find.text('OPEN_TARGET'));
      await tester.pumpAndSettle();

      final feeField = find.widgetWithText(TextField, 'Fee (SAR)');
      await tester.ensureVisible(feeField);
      await tester.enterText(feeField, '6.50');
      await tester.pump();

      final confirmBtn = find.text('Confirm & Save Transaction');
      await tester.ensureVisible(confirmBtn);
      await tester.pumpAndSettle();
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      expect(detectedCalls.length, 1);
      expect(detectedCalls.single['amount'], 300.0);
      expect(detectedCalls.single['fee'], 6.5);
      expect(detectedCalls.single['messageHash'], 'synthetic-stable-hash-001');
      expect(detectedCalls.single.containsKey('rawMessage'), isFalse);
      expect(detectedCalls.single.toString(), isNot(contains('SECRET_RAW_SMS_DO_NOT_SEND')));
    });
  });
}

class _EmptyCommitmentsNotifier extends CommitmentsNotifier {
  _EmptyCommitmentsNotifier(super.ref) {
    state = const AsyncValue.data([]);
  }

  @override
  Future<void> loadCommitments() async {
    if (mounted) state = const AsyncValue.data([]);
  }
}
