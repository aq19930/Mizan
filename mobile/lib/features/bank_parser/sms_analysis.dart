import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mobile/core/money/sar_money.dart';

const smsChannel = MethodChannel('mizan/sms');
const labels = {
  'DUE': 'فاتورة مستحقة • بدون خصم',
  'BILL_PAYMENT': 'فاتورة مسددة',
  'PURCHASE': 'شراء',
  'SALARY': 'راتب',
  'DEPOSIT': 'إيداع',
  'TRANSFER_IN': 'حوالة واردة',
  'TRANSFER_OUT': 'حوالة صادرة',
  'REFUND': 'استرداد',
  'ATM_WITHDRAWAL': 'سحب نقدي',
  'FEE': 'رسوم',
  'SUBSCRIPTION': 'اشتراك',
};
const credits = {'DEPOSIT', 'SALARY', 'TRANSFER_IN', 'REFUND'};
final _terms = <String, String>{
  r'شراء|مشتريات|purchase|\bpos\b': 'purchase',
  'خصم|debit(?:ed)?': 'debit',
  'راتب|salary|payroll': 'salary',
  'ايداع|إيداع|deposit(?:ed)?|credited': 'deposit',
  'استرداد|استرجاع|refund(?:ed)?': 'refund',
  'تحويل|حوالة|transfer': 'transfer',
  'وارد|استلمت|incoming|received': 'incoming',
  'صادر|ارسلت|أرسلت|outgoing|sent': 'outgoing',
  'فاتور|فواتير|bill|invoice': 'bill',
  'غير مدفوع|غير مسدد|unpaid|استحقاق|مستحق|مطلوب|للسداد|يرجى سداد|due|outstanding': 'due',
  'صدرت|اصدار|إصدار|issued': 'issued',
  r'تم سداد|تم دفع|مدفوع|مسدد|\bpaid\b|payment successful|payment received': 'paid',
  'سداد|دفع|payment': 'payment',
  'سحب|withdrawal': 'withdrawal',
  'رسوم|fee': 'fee',
  'اشتراك|subscription': 'subscription',
};

Map<String, dynamic>? extractSms(String raw, String sender, int time) {
  if (raw.length > 4000) return null;
  var text = raw
      .toLowerCase()
      .replaceAll('٫', '.')
      .replaceAll('٬', ',')
      .replaceAll(RegExp('[\u200e\u200f\u061c]'), '');
  for (var i = 0; i < 10; i++) {
    text = text
        .replaceAll('٠١٢٣٤٥٦٧٨٩'[i], '$i')
        .replaceAll('۰۱۲۳۴۵۶۷۸۹'[i], '$i');
  }
  if (RegExp(
    r'رمز|كود|تحقق|مرور|الرقم\s+السري|رقم\s+سري|كلمة\s+السر|كلمه\s+السر|رقم\s+التحقق|رقم\s+التفعيل|سري\s+مؤقت|لا\s+تشارك|لا\s+تفصح|عدم\s+مشارك|otp|password|pass\s*code|security\s*code|secret\s*(?:code|number)|auth(?:entication)?\s*code|confirmation\s*code|access\s*code|login\s*code|temporary\s*(?:code|pin|password)|\byour\s+code\b|\b(?:use\s+)?code\s*(?:is|:)\s*\d{4,8}\b|verification|one.time|\bpin\b|\b(?:cvv|cvc)\b|do\s+not\s+share|declin|failed|reject|مرفوض|رفض|فشل|لم تتم|لم يتم|not paid|unsuccessful|تعذر|عرض خاص|اشتر الآن|offer|usd|eur|aed',
  ).hasMatch(text)) {
    return null;
  }
  const currency = r'(?:ريال|ر\.?\s?س|sar|﷼)';
  const number = r'(\d{1,3}(?:,\d{3})+|\d{1,9})(\.\d{1,2})?';
  final money = RegExp(
    '(?<![0-9.,])$number\\s*$currency|$currency\\s*:?\\s*$number(?![0-9]|[.,]\\d)',
  );
  final allMoneyMatches = money.allMatches(text).toList();
  if (allMoneyMatches.isEmpty) return null;

  // Detect explicit fee clauses (e.g. "رسوم 5.75 ريال", "fee: SAR 5.75",
  // "including fee 5", "الرسوم والضريبة 5 ريال", "fee and VAT SAR 5.00") only
  // when a distinct principal amount also exists.
  final feePattern = RegExp(
    '(?:الرسوم|رسوم(?:\\s+التحويل|\\s+العملية)?|العمولة|عمولة|fees?|charges?)'
    '(?:\\s+(?:و\\s*(?:الضريب[ةه]|ضريب[ةه](?:\\s+القيم[ةه]\\s+المضاف[ةه])?)|(?:and|&)\\s+(?:the\\s+)?(?:vat|tax|value\\s+added\\s+tax)))?'
    '\\s*:?\\s*(?:$currency\\s*:?\\s*)?$number(?:\\s*$currency)?',
  );
  final feeMatches = feePattern.allMatches(text).toList();
  int feeMinor = 0;
  bool feeIncluded = false;
  bool feeAmbiguous = false;
  RegExpMatch principalMatch = allMoneyMatches.first;

  if (feeMatches.isNotEmpty) {
    final feeMatch = feeMatches.first;
    final nonFeeMatches = allMoneyMatches.where(
      (m) => m.end <= feeMatch.start || m.start >= feeMatch.end,
    );
    if (nonFeeMatches.isNotEmpty) {
      principalMatch = nonFeeMatches.first;
      final feeStr = (feeMatch[1]! + (feeMatch[2] ?? '')).replaceAll(',', '');
      final parsedFeeMinor = SarMoney.tryParseStrictInputMinor(feeStr) ?? 0;
      if (parsedFeeMinor > 0) {
        feeMinor = parsedFeeMinor;
      }
      if (feeMatches.length > 1) {
        feeAmbiguous = true;
      }
    }
  }

  final principalStr =
      ((principalMatch[1] ?? principalMatch[3]!) +
              (principalMatch[2] ?? principalMatch[4] ?? ''))
          .replaceAll(',', '');
  final statedAmountMinor = SarMoney.tryParseStrictInputMinor(principalStr);
  if (statedAmountMinor == null || statedAmountMinor <= 0) return null;

  int amountMinor = statedAmountMinor;
  if (feeMinor > 0) {
    const feeNoun =
        r'(?:الرسوم|رسوم(?:\s+التحويل|\s+العملية)?|العمولة|عمولة|(?:a\s+|the\s+)?(?:transfer\s+|service\s+|transaction\s+)?(?:fees?|charges?))';
    const taxNoun =
        r'(?:(?:\d{1,2}(?:\.\d{1,2})?\s*%\s+)?(?:الضريب[ةه]|ضريب[ةه](?:\s+القيم[ةه]\s+المضاف[ةه])?|القيم[ةه]\s+المضاف[ةه])|(?:the\s+)?(?:\d{1,2}(?:\.\d{1,2})?\s*%\s+)?(?:vat|tax|value\s+added\s+tax)\b)';
    final optionalFeeValue =
        '(?:\\s*:?\\s*(?:$currency\\s*:?\\s*)?$number(?:\\s*$currency)?)?';

    // Handle combined VAT + fee clauses BEFORE stripping standalone VAT
    // modifiers so wording like "شاملة الضريبة والرسوم 5 ريال" or
    // "including VAT and fee SAR 5.00" keeps the inclusive cue bound to the
    // fee (FIN-022), while negated combined wording stays additive.
    final combinedNegatedTaxAndFee = RegExp(
      '(?:غير\\s+(?:شامل[ةًًا]?|مشمول[ةًًا]?|متضمن[ةًًا]?)|لا\\s+(?:يشمل|تشمل|يتضمن|تتضمن)|باستثناء|دون|بدون)\\s+(?:$taxNoun\\s+و\\s*$feeNoun|$feeNoun\\s+و\\s*$taxNoun)'
      '|'
      "(?:\\bnot\\s+includ(?:ing|ed|es)\\b|\\bdoes\\s+not\\s+include\\b|\\bdoesn'?t\\s+include\\b|\\bnot\\s+inclusive(?:\\s+of)?\\b|\\bexclud(?:ing|ed|es)\\b|\\bexcl\\.?|\\bwithout\\b)\\s+(?:$taxNoun\\s+(?:and|&)\\s+$feeNoun|$feeNoun\\s+(?:and|&)\\s+$taxNoun)",
    );
    final hasCombinedNegatedTaxAndFee = combinedNegatedTaxAndFee.hasMatch(text);
    final textAfterCombinedNegated = text.replaceAll(
      combinedNegatedTaxAndFee,
      ' ',
    );

    final combinedInclusiveTaxAndFee = RegExp(
      '(?:شامل[ةًًا]?|مشمول[ةًًا]?|متضمن[ةًًا]?|بما\\s+في(?:ها|ه)|من\\s+ضمن(?:ها|ه))\\s+(?:$taxNoun\\s+و\\s*$feeNoun|$feeNoun\\s+و\\s*$taxNoun)'
      '|'
      '(?:\\binclud(?:ing|ed|es)\\b|\\bincl\\.?|\\binclusive\\s+of\\b)\\s+(?:$taxNoun\\s+(?:and|&)\\s+$feeNoun|$feeNoun\\s+(?:and|&)\\s+$taxNoun)',
    );
    final hasCombinedInclusiveTaxAndFee = combinedInclusiveTaxAndFee.hasMatch(
      textAfterCombinedNegated,
    );
    final textAfterCombined = textAfterCombinedNegated.replaceAll(
      combinedInclusiveTaxAndFee,
      ' ',
    );

    // Strip standalone VAT/tax inclusion or exclusion modifiers (FIN-022) so
    // wording such as "شاملة الضريبة" or "including VAT" on the fee is never
    // mistaken for the principal amount including the fee.
    final taxModifierClause = RegExp(
      r'(?:(?:غير|بدون|دون|باستثناء)\s+|لا\s+(?:يشمل|تشمل|يتضمن|تتضمن)\s+)?'
      r'(?:شامل[ةًًا]?|مشمول[ةًًا]?|متضمن[ةًًا]?|بما\s+في(?:ها|ه))\s+'
      r'(?:\d{1,2}(?:\.\d{1,2})?\s*%\s+)?'
      r'(?:الضريب[ةه]|ضريب[ةه](?:\s+القيم[ةه]\s+المضاف[ةه])?|القيم[ةه]\s+المضاف[ةه])'
      r'|'
      r"(?:not\s+|does\s+not\s+|doesn'?t\s+)?(?:includ(?:ing|ed|es)|incl\.?|inclusive\s+of|exclud(?:ing|ed|es)|excl\.?|without)\s+"
      r'(?:the\s+)?(?:\d{1,2}(?:\.\d{1,2})?\s*%\s+)?(?:vat|tax|value\s+added\s+tax)\b'
      r'|'
      r'\b(?:vat|tax)\s+(?:\d{1,2}(?:\.\d{1,2})?\s*%\s+)?(?:not\s+)?(?:inclusive|included|incl\.?|excluded|excl\.?)\b',
    );
    final textWithoutTaxModifiers = textAfterCombined.replaceAll(
      taxModifierClause,
      ' ',
    );

    // Detect and strip explicit fee negation or additive wording (FIN-022)
    // before checking for fee-inclusive phrasing so negated text such as
    // "غير مشمولة الرسوم" or "not including fee" never triggers deduction.
    final feeAdditiveOrNegatedClause = RegExp(
      '(?:غير\\s+(?:شامل[ةًًا]?|مشمول[ةًًا]?|متضمن[ةًًا]?)|لا\\s+(?:يشمل|تشمل|يتضمن|تتضمن)|باستثناء|دون|بدون)\\s*$feeNoun?'
      '|'
      '$feeNoun$optionalFeeValue\\s*(?:غير\\s+(?:شامل[ةًًا]?|مشمول[ةًًا]?|متضمن[ةًًا]?)|منفصل[ةًًا]?|إضافي[ةًًا]?|اضافي[ةًًا]?)'
      '|'
      "(?:\\bnot\\s+includ(?:ing|ed|es)\\b|\\bdoes\\s+not\\s+include\\b|\\bdoesn'?t\\s+include\\b|\\bnot\\s+inclusive(?:\\s+of)?\\b|\\bexclud(?:ing|ed|es)\\b|\\bexcl\\.?|\\bwithout\\b)\\s*$feeNoun?"
      '|'
      '$feeNoun$optionalFeeValue\\s+(?:is\\s+|are\\s+)?(?:not\\s+included|excluded|separate|extra|additional)\\b'
      '|'
      'إضاف[ةي]|اضاف[ةي]|زائد|بالإضافة|بالاضافة|\\bplus\\b|\\+\\s*$feeNoun',
    );
    final hasExplicitAdditiveOrNegated = hasCombinedNegatedTaxAndFee ||
        feeAdditiveOrNegatedClause.hasMatch(
          textWithoutTaxModifiers,
        );
    final textWithoutNegatedFee = textWithoutTaxModifiers.replaceAll(
      feeAdditiveOrNegatedClause,
      ' ',
    );

    // Only treat the stated amount as inclusive of the fee when an un-negated
    // inclusive phrase directly modifies a fee/charge noun (FIN-020 / FIN-022).
    final feeInclusiveClause = RegExp(
      '(?:شامل[ةًًا]?|مشمول[ةًًا]?|متضمن[ةًًا]?|بما\\s+في(?:ها|ه)|من\\s+ضمن(?:ها|ه))\\s+$feeNoun'
      '|'
      '$feeNoun$optionalFeeValue\\s+(?:مشمول[ةًًا]?|متضمن[ةًًا]?|شامل[ةًًا]?|ضمن\\s+(?:المبلغ|الإجمالي|الاجمالي))'
      '|'
      '(?:\\binclud(?:ing|ed|es)\\b|\\bincl\\.?|\\binclusive\\s+of\\b)\\s+$feeNoun'
      '|'
      '$feeNoun$optionalFeeValue\\s+(?:is\\s+|are\\s+)?(?:included|inclusive|incl\\.?)(?![a-z])',
    );
    final hasExplicitFeeInclusive = hasCombinedInclusiveTaxAndFee ||
        feeInclusiveClause.hasMatch(
          textWithoutNegatedFee,
        );

    // Any remaining unqualified inclusive keyword (not bound to VAT/tax and
    // not clearly bound to the fee) is treated as ambiguous and stops for
    // explicit user confirmation rather than silently deducting the fee.
    final unqualifiedInclusive = RegExp(
      r'شامل[ةًًا]?|مشمول[ةًًا]?|بما\s+في(?:ها|ه)|متضمن[ةًًا]?|من\s+ضمن(?:ها|ه)|\binclud(?:ing|ed|es)\b|\bincl\.?|\binclusive\b',
    );
    final hasUnqualifiedInclusive = !hasExplicitFeeInclusive &&
        unqualifiedInclusive.hasMatch(textWithoutNegatedFee);

    final hasAmbiguousTotalOrWithFee = RegExp(
      r'إجمالي|اجمالي|المجموع|\btotal\b|مع\s+(?:الرسوم|رسوم)|\bwith\s+(?:a\s+)?fees?\b',
    ).hasMatch(textWithoutNegatedFee);

    if (hasExplicitFeeInclusive && hasExplicitAdditiveOrNegated) {
      feeAmbiguous = true;
    } else if (hasExplicitFeeInclusive) {
      if (statedAmountMinor > feeMinor) {
        // Decompose gross total into net principal + fee so total debit stays
        // equal to the stated gross total (FIN-020: never double-count fees).
        amountMinor = statedAmountMinor - feeMinor;
        feeIncluded = true;
      } else {
        feeAmbiguous = true;
      }
    } else if (hasUnqualifiedInclusive) {
      // Inclusive wording appears without clarifying whether it applies to
      // the fee; keep stated amount and require explicit user confirmation.
      feeAmbiguous = true;
    } else if (!hasExplicitAdditiveOrNegated && hasAmbiguousTotalOrWithFee) {
      // Ambiguous whether the stated total already includes the fee; stop for
      // explicit user review and confirmation (FIN-020).
      feeAmbiguous = true;
    }
  }

  final amount = SarMoney.toApiJsonNumber(amountMinor);
  final hits = <int, String>{};
  for (final e in _terms.entries) {
    for (final m in RegExp(e.key).allMatches(text)) {
      hits.putIfAbsent(m.start, () => e.value);
    }
  }
  final cues = (hits.keys.toList()..sort())
      .map((i) => hits[i]!)
      .take(24)
      .toList();
  if (cues.isEmpty) return null;
  final has = cues.contains;
  final due = has('due') || has('issued') || has('bill');
  final kind = due && (!has('paid') || RegExp('غير مدفوع|غير مسدد|unpaid').hasMatch(text))
      ? 'DUE'
      : has('paid') || has('payment')
      ? 'BILL_PAYMENT'
      : has('salary')
      ? 'SALARY'
      : has('refund')
      ? 'REFUND'
      : has('purchase')
      ? 'PURCHASE'
      : has('incoming')
      ? 'TRANSFER_IN'
      : has('outgoing')
      ? 'TRANSFER_OUT'
      : has('deposit')
      ? 'DEPOSIT'
      : has('withdrawal')
      ? 'ATM_WITHDRAWAL'
      : has('subscription')
      ? 'SUBSCRIPTION'
      : has('fee')
      ? 'FEE'
      : has('debit')
      ? 'PURCHASE'
      : '';
  final hash = sha256.convert(utf8.encode('$sender|$time|$raw')).toString();
  final direction = kind == 'DUE'
      ? 'DUE'
      : credits.contains(kind)
      ? 'IN'
      : 'OUT';
  final totalDebitMinor = direction == 'OUT'
      ? SarMoney.add(amountMinor, feeMinor)
      : 0;
  return {
    'hash': hash,
    'sender': sender,
    'time': time,
    'amount': amount,
    'amountMinor': amountMinor,
    'fee': SarMoney.toApiJsonNumber(feeMinor),
    'feeMinor': feeMinor,
    'totalDebitMinor': totalDebitMinor,
    'feeIncluded': feeIncluded,
    'feeAmbiguous': feeAmbiguous,
    'currency': 'SAR',
    'direction': direction,
    'kind': kind,
    'cues': cues,
    'ai': false,
    'multiple': allMoneyMatches.length > 1 || feeMinor > 0,
  };
}

Future<void> classify(Map<String, dynamic> item, Dio dio) async {
  try {
    final response = await dio
        .post('/messages/classify', data: item['cues'])
        .timeout(const Duration(seconds: 4));
    final kind = response.data?['kind'];
    if (labels.containsKey(kind) && (item['kind'] != 'DUE' || kind == 'DUE')) {
      item['kind'] = kind;
      item['ai'] = true;
    }
  } catch (_) {
    /* Local suggestion stays available when offline. */
  }
}

Future<bool> processSms(FlutterSecureStorage storage, Dio dio) async {
  final owner = await storage.read(key: 'smsOwner');
  if (owner == null || owner != await storage.read(key: 'owner')) return false;
  final msg = await smsChannel.invokeMapMethod<String, dynamic>('message');
  if (msg == null) return false;
  final item = extractSms(msg['text'], msg['sender'], msg['time']);
  if (item == null) return false;
  final key = "review.$owner.${item['hash']}";
  if (await storage.containsKey(key: key)) return false;
  await storage.write(key: key, value: jsonEncode(item));
  await classify(item, dio);
  if (owner != await storage.read(key: 'smsOwner') ||
      await storage.read(key: key) == 'done') {
    return false;
  }
  await storage.write(key: key, value: jsonEncode(item));
  return true;
}
