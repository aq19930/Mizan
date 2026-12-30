import 'package:mobile/features/bank_parser/sms_analysis.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/network/dio_client.dart';
import 'package:mobile/features/bank_parser/sms_inbox.dart';
import 'package:mobile/features/auth/data/auth_repository.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Background intake requires consent and suppresses duplicates',
    () async {
      const store = FlutterSecureStorage();
      FlutterSecureStorage.setMockInitialValues({'owner': 'u'});
      var reads = 0;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(smsChannel, (
        call,
      ) async {
        reads++;
        return {
          'text': 'شراء 50 ريال لدى متجر خاص',
          'sender': 'Bank',
          'time': 1000,
        };
      });
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) => h.resolve(
              Response(
                requestOptions: o,
                statusCode: 200,
                data: {'kind': 'PURCHASE'},
              ),
            ),
          ),
        );
      expect(await processSms(store, dio), false);
      expect(reads, 0);
      await store.write(key: 'smsOwner', value: 'u');
      expect(await processSms(store, dio), true);
      expect(await processSms(store, dio), false);
      final saved = await store.readAll();
      expect(saved.keys.where((k) => k.startsWith('review.')), hasLength(1));
      expect(saved.toString(), isNot(contains('متجر خاص')));
    },
  );

  for (final approve in [true, false]) {
    testWidgets('Review financial SMS, approve=$approve', (tester) async {
      tester.view.physicalSize = const Size(1000, 1900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      FlutterSecureStorage.setMockInitialValues({'owner': 'u'});
      final calls = <RequestOptions>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              calls.add(o);
              h.resolve(
                Response(
                  requestOptions: o,
                  statusCode: 200,
                  data: {'kind': 'PURCHASE'},
                ),
              );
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
        'شراء 45 ريال لدى متجر خاص بطاقة 1234',
      );
      await tester.tap(find.text('تحليل الرسالة'));
      await tester.pumpAndSettle();
      expect(calls.single.path, '/messages/classify');
      expect(calls.single.data, ['purchase']);
      await tester.tap(
        find.text(approve ? 'موافقة • تسجيل مصروف' : 'رفض الإضافة'),
      );
      await tester.pumpAndSettle();
      expect(calls.length, approve ? 2 : 1);
      if (approve) {
        expect(calls.last.path, '/transactions/detected');
        expect(calls.last.data['amount'], 45);
        expect(calls.last.data.toString(), isNot(contains('1234')));
      }
      expect(find.text('بانتظار موافقتك (0)'), findsOneWidget);
    });
  }
  test('Login failure never creates local session', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) => h.reject(DioException(requestOptions: o)),
        ),
      );
    const store = FlutterSecureStorage();
    await expectLater(
      AuthRepository(
        dio,
        store,
      ).login(email: 'user@example.org', password: 'wrong'),
      throwsA(isA<DioException>()),
    );
    expect(await store.readAll(), isEmpty);
  });
}
