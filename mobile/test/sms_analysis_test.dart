import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/bank_parser/sms_analysis.dart';

void main() {
  test('Deposit and unpaid invoice are not purchases', () {
    expect(extractSms('Deposit SAR 400', '', 1)!['kind'], 'DEPOSIT');
    expect(extractSms('Unpaid invoice SAR 400', '', 1)!['kind'], 'DUE');
    expect(
      extractSms('فاتورة غير مسددة بقيمة 100 ريال', '', 1)!['kind'],
      'DUE',
    );
  });
  test('Arabic purchase and balance', () {
    final x = extractSms('شراء ١٬٢٣٤٫٥٠ ر.س الرصيد 5000 ريال', 'Bank', 1)!;
    expect(x['amount'], 1234.50);
    expect(x['kind'], 'PURCHASE');
    expect(x['multiple'], true);
    expect(x['cues'], ['purchase']);
  });
  test('Bills and payments are distinct', () {
    expect(extractSms('صدرت فاتورة بقيمة 120 ريال', '', 1)!['kind'], 'DUE');
    expect(
      extractSms('تم سداد فاتورة 120 ريال', '', 1)!['kind'],
      'BILL_PAYMENT',
    );
    expect(extractSms('Invoice due SAR 120.00', '', 1)!['kind'], 'DUE');
  });
  test('Never ingest OTP, declines or unrelated messages', () {
    for (final s in [
      'رمز شراء 1234 بمبلغ 200 ريال',
      'OTP purchase SAR 50',
      'declined purchase SAR 50',
      'Hello SAR 20',
    ]) {
      expect(extractSms(s, '', 1), isNull);
    }
  });
  test('Repeated delivery has stable id', () {
    final x = extractSms('Salary SAR 5500', 'bank', 2)!;
    expect(x['kind'], 'SALARY');
    expect(x['hash'], extractSms('Salary SAR 5500', 'bank', 2)!['hash']);
  });
}
