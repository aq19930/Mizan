import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/date/riyadh_date.dart';
import '../../core/money/sar_money.dart';
import '../../core/network/dio_client.dart';
import '../../core/notifications/notification_service.dart';
import '../auth/presentation/auth_state_provider.dart';
import '../budgets/presentation/budget_provider.dart';
import '../home/presentation/dashboard_provider.dart';
import '../commitments/presentation/commitments_provider.dart';
import '../transactions/presentation/transactions_provider.dart';
import 'sms_analysis.dart';

class SmsInbox extends ConsumerStatefulWidget {
  const SmsInbox({super.key});
  @override
  ConsumerState<SmsInbox> createState() => _Inbox();
}

class _Inbox extends ConsumerState<SmsInbox> {
  final input = TextEditingController();
  bool enabled = false, busy = false;
  String? owner;
  Map<String, Map<String, dynamic>> queue = {};
  bool get android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void hint(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> load() async {
    final store = ref.read(secureStorageProvider);
    final authState = ref.read(authStateProvider);
    final all = await store.readAll();
    final storedOwner = all['owner']?.trim();
    final activeAuthOwner = authState.isAuthenticated ? authState.user?.id.trim() : null;

    // Require a valid non-empty owner; if an authenticated session is active,
    // storedOwner must strictly match the authenticated user ID.
    final resolvedOwner = (storedOwner != null &&
            storedOwner.isNotEmpty &&
            (activeAuthOwner == null ||
                activeAuthOwner.isEmpty ||
                activeAuthOwner == storedOwner))
        ? storedOwner
        : null;

    owner = resolvedOwner;
    if (resolvedOwner == null) {
      if (!mounted) return;
      setState(() {
        enabled = false;
        queue = {};
      });
      return;
    }

    final on =
        android &&
        all['smsOwner'] == resolvedOwner &&
        await smsChannel.invokeMethod<bool>('allowed') == true;
    final prefix = 'review.$resolvedOwner.';
    if (!mounted) return;
    setState(() {
      enabled = on;
      queue = {
        for (final e in all.entries)
          if (e.key.startsWith(prefix) && e.value != 'done')
            e.key: jsonDecode(e.value),
      };
    });
  }

  Future<void> toggle(bool value) async {
    final currentOwner = owner;
    if (currentOwner == null || currentOwner.isEmpty) return;
    final store = ref.read(secureStorageProvider);
    if (value) {
      if (!await NotificationService().requestPermissions() ||
          await smsChannel.invokeMethod<bool>('enable') != true) {
        hint('فعّل أذونات الرسائل والإشعارات من إعدادات الجهاز');
        return;
      }
      await store.write(key: 'smsOwner', value: currentOwner);
    } else {
      await store.delete(key: 'smsOwner');
    }
    await load();
  }

  Future<void> manual() async {
    final currentOwner = owner;
    if (currentOwner == null || currentOwner.isEmpty) {
      hint('يرجى تسجيل الدخول أولاً');
      return;
    }
    final item = extractSms(input.text.trim(), '', 0);
    if (item == null) {
      hint(
        'لم نجد عملية بالريال قابلة للمراجعة، أو تحتوي الرسالة على رمز أمان',
      );
      return;
    }
    setState(() => busy = true);
    try {
      final store = ref.read(secureStorageProvider);
      final liveOwner = await store.read(key: 'owner');
      if (liveOwner != currentOwner) {
        await load();
        return;
      }
      final key = "review.$currentOwner.${item['hash']}";
      if (await store.containsKey(key: key)) {
        hint('سبق تحليل هذه الرسالة');
        return;
      }
      item['time'] = DateTime.now().millisecondsSinceEpoch;
      await classify(item, ref.read(dioProvider));
      if (await store.read(key: 'owner') != currentOwner) {
        await load();
        return;
      }
      await store.write(key: key, value: jsonEncode(item));
      if (mounted) {
        input.clear();
        await load();
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authStateProvider, (previous, next) {
      if (previous?.user?.id != next.user?.id ||
          previous?.isAuthenticated != next.isAuthenticated) {
        setState(() {
          enabled = false;
          queue = {};
          owner = null;
        });
        load();
      }
    });
    return Scaffold(
    appBar: AppBar(title: const Text('مراجعة الرسائل والفواتير')),
    body: RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text(
            'يُستخرج المبلغ على جهازك. عند التفعيل أو التحليل اليدوي نرسل إلى Gemini عبر ميزان كلمات تصنيف فقط، دون النص أو المبلغ أو المرسل. لا نحفظ عملية في حسابك إلا بموافقتك.',
          ),
          if (android)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('تحليل رسائل SMS الجديدة'),
              subtitle: const Text(
                'يشمل رسائل البنوك ومقدمي الخدمات بالريال السعودي',
              ),
              value: enabled,
              onChanged: owner == null ? null : toggle,
            ),
          const SizedBox(height: 16),
          TextField(
            controller: input,
            maxLines: 3,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'الصق رسالة مالية بدون رموز تحقق',
            ),
          ),
          FilledButton.icon(
            onPressed: busy || owner == null ? null : manual,
            icon: const Icon(Icons.auto_awesome),
            label: Text(busy ? 'جارٍ التحليل…' : 'تحليل الرسالة'),
          ),
          const Divider(height: 36),
          Text(
            'بانتظار موافقتك (${queue.length})',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          for (final e in queue.entries)
            _Review(
              key: ValueKey(e.key),
              storageKey: e.key,
              item: e.value,
              reload: load,
            ),
        ],
      ),
    ),
  );
  }
}

class _Review extends ConsumerStatefulWidget {
  final String storageKey;
  final Map<String, dynamic> item;
  final Future<void> Function() reload;
  const _Review({
    super.key,
    required this.storageKey,
    required this.item,
    required this.reload,
  });
  @override
  ConsumerState<_Review> createState() => _ReviewState();
}

class _ReviewState extends ConsumerState<_Review> {
  late String kind = widget.item['kind']?.toString() ?? '';
  late final TextEditingController amount = TextEditingController(
    text: _initialAmountText(),
  );
  late final TextEditingController fee = TextEditingController(
    text: _initialFeeText(),
  );
  late final TextEditingController name = TextEditingController(
    text: widget.item['merchant']?.toString() ?? '',
  );
  DateTime? due;
  bool busy = false;
  bool feeAmbiguityConfirmed = false;
  String? errorMessage;

  bool get _hasFeeAmbiguity => widget.item['feeAmbiguous'] == true;
  bool get _hasIncludedFee => widget.item['feeIncluded'] == true;

  String _initialAmountText() {
    final minor = widget.item['amountMinor'];
    if (minor is int && minor > 0) return SarMoney.formatMinor(minor);
    final parsed = SarMoney.tryParseMinor(widget.item['amount']);
    if (parsed != null && parsed > 0) return SarMoney.formatMinor(parsed);
    return widget.item['amount']?.toString() ?? '';
  }

  String _initialFeeText() {
    final minor = widget.item['feeMinor'];
    if (minor is int && minor > 0) return SarMoney.formatMinor(minor);
    final parsed = SarMoney.tryParseMinor(widget.item['fee']);
    if (parsed != null && parsed > 0) return SarMoney.formatMinor(parsed);
    return '0.00';
  }

  @override
  void dispose() {
    amount.dispose();
    fee.dispose();
    name.dispose();
    super.dispose();
  }

  void hint(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> decide(bool approve) async {
    if (busy) return;
    final bill = kind == 'DUE';
    final amountMinor = SarMoney.tryParseStrictInputMinor(amount.text);
    final feeRaw = fee.text.trim();
    final feeMinor = feeRaw.isEmpty
        ? 0
        : SarMoney.tryParseStrictInputMinor(feeRaw);

    if (approve &&
        (kind.isEmpty ||
            amountMinor == null ||
            amountMinor <= 0 ||
            amountMinor > 99999999999)) {
      setState(() => errorMessage = 'راجع المبلغ ونوع العملية');
      hint('راجع المبلغ ونوع العملية');
      return;
    }
    if (approve && !bill && (feeMinor == null || feeMinor < 0 || feeMinor > 99999999999)) {
      setState(() => errorMessage = 'راجع قيمة الرسوم (يجب أن تكون صفراً أو أكبر)');
      hint('راجع قيمة الرسوم (يجب أن تكون صفراً أو أكبر)');
      return;
    }
    if (approve && !bill && _hasFeeAmbiguity && !feeAmbiguityConfirmed) {
      setState(
        () => errorMessage =
            'يوجد غموض في شمول الرسوم؛ يرجى مراجعة صافي المبلغ والرسوم وتأكيد صحتهما قبل الموافقة.',
      );
      hint('أكد صافي المبلغ والرسوم أولاً بسبب غموض نص الرسالة');
      return;
    }
    if (approve && bill && due == null) {
      setState(() => errorMessage = 'اختر تاريخ استحقاق الفاتورة');
      hint('اختر تاريخ استحقاق الفاتورة');
      return;
    }
    setState(() {
      busy = true;
      errorMessage = null;
    });
    try {
      final store = ref.read(secureStorageProvider);
      final owner = await store.read(key: 'owner');
      if (owner == null || !widget.storageKey.startsWith('review.$owner.')) {
        return;
      }
      if (approve) {
        final title = name.text.trim().isEmpty
            ? (labels[kind] ?? kind)
            : name.text.trim();
        final eventInstant = DateTime.fromMillisecondsSinceEpoch(
          widget.item['time'],
          isUtc: true,
        );
        final date = eventInstant.toIso8601String();
        final riyadhStartDate = RiyadhDate.fromInstantToRiyadhDayUtc(
          eventInstant,
        ).toIso8601String();
        final hash = widget.item['hash']?.toString() ?? '';
        final currency = widget.item['currency']?.toString() ?? 'SAR';
        final effectiveFeeMinor = bill ? 0 : (feeMinor ?? 0);
        final isCredit = credits.contains(kind);

        await ref
            .read(dioProvider)
            .post(
              bill ? '/commitments' : '/transactions/detected',
              data: {
                'amount': SarMoney.toApiJsonNumber(amountMinor!),
                'currency': currency,
                if (bill) ...{
                  'title': title,
                  'category': 'Utilities',
                  'frequency': 'OneTime',
                  'isRecurring': false,
                  'autoRenew': false,
                  'startDate': riyadhStartDate,
                  'dueDate': RiyadhDate.formatCalendarDayIsoUtc(due!),
                  'reference': 'sms:$hash',
                } else ...{
                  'type': kind,
                  'direction': isCredit ? 'IN' : 'OUT',
                  'fee': SarMoney.toApiJsonNumber(effectiveFeeMinor),
                  'merchant': title,
                  'transactionDate': date,
                  'source': 'SMS',
                  'confidence': 1.0,
                  'messageHash': hash,
                  'parserVersion': 'sms-2',
                },
              },
            );
        if (mounted) {
          ref.invalidate(walletsProvider);
          ref.invalidate(dashboardProvider);
          ref.invalidate(transactionsProvider);
          ref.invalidate(budgetsProvider);
          ref.invalidate(commitmentsProvider);
        }
      }
      await store.write(key: widget.storageKey, value: 'done');
      hint(approve ? 'تمت الإضافة' : 'تم الرفض بدون إضافة');
      if (mounted) await widget.reload();
    } catch (_) {
      if (mounted) {
        setState(() => errorMessage = 'تعذر تأكيد العملية، حاول مجدداً');
      }
      hint('تعذر تأكيد العملية، حاول مجدداً');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final stamp = RiyadhDate.formatRiyadhDateTime(
      DateTime.fromMillisecondsSinceEpoch(item['time'], isUtc: true),
    );
    final currency = item['currency']?.toString() ?? 'SAR';
    final isBill = kind == 'DUE';
    final isCredit = credits.contains(kind);
    final directionBadge = isBill
        ? 'التزام غير مسدد • بدون خصم'
        : isCredit
        ? 'اتجاه العملية: دخل (+)'
        : 'اتجاه العملية: مصروف (-)';
    final currentAmountMinor = SarMoney.tryParseStrictInputMinor(amount.text) ?? 0;
    final currentFeeMinor = isBill
        ? 0
        : (SarMoney.tryParseStrictInputMinor(fee.text.trim().isEmpty ? '0' : fee.text) ?? 0);
    final totalDebitMinor = (!isBill && !isCredit)
        ? SarMoney.add(currentAmountMinor, currentFeeMinor)
        : 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              "${item['ai'] ? 'Gemini' : 'تحليل محلي'} • ${item['sender']} • $stamp",
            ),
            const SizedBox(height: 6),
            Text(
              '$directionBadge • $currency',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            if (_hasIncludedFee && !isBill)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'الرسوم مشمولة في إجمالي الرسالة — تم فصل صافي المبلغ والرسوم للمراجعة دون مضاعفة.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (_hasFeeAmbiguity && !isBill)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'غموض في شمول الرسوم: تأكد من صافي المبلغ والرسوم قبل الموافقة لتفادي مضاعفة الخصم.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: feeAmbiguityConfirmed,
                      onChanged: busy
                          ? null
                          : (v) => setState(
                              () => feeAmbiguityConfirmed = v ?? false,
                            ),
                      title: const Text(
                        'راجعت صافي المبلغ والرسوم والإجمالي النهائي وأؤكد صحتها',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            if (item['multiple'] == true)
              const Text(
                'ورد أكثر من مبلغ. تأكد من مبلغ العملية والرسوم قبل الموافقة.',
              ),
            if (errorMessage != null) ...[
              const SizedBox(height: 6),
              Text(
                errorMessage!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            DropdownButtonFormField<String>(
              initialValue: kind.isEmpty ? null : kind,
              hint: const Text('اختر النوع'),
              isExpanded: true,
              items: [
                for (final k in labels.keys)
                  DropdownMenuItem(value: k, child: Text(labels[k]!)),
              ],
              onChanged: busy ? null : (v) => setState(() => kind = v!),
            ),
            TextField(
              controller: amount,
              enabled: !busy,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: _hasIncludedFee && !isBill
                    ? 'صافي المبلغ ($currency)'
                    : 'المبلغ ($currency)',
              ),
            ),
            if (!isBill)
              TextField(
                controller: fee,
                enabled: !busy,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'الرسوم ($currency)',
                ),
              ),
            if (!isBill && !isCredit && currentFeeMinor > 0) ...[
              const SizedBox(height: 6),
              Text(
                'إجمالي الخصم: ${SarMoney.formatMinor(totalDebitMinor)} $currency',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
            TextField(
              controller: name,
              enabled: !busy,
              decoration: const InputDecoration(
                labelText: 'اسم الجهة / التاجر (اختياري)',
              ),
            ),
            if (kind == 'DUE')
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () async {
                        final d = await showDatePicker(
                          context: context,
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                          initialDate: due ?? DateTime.now(),
                        );
                        if (d != null && mounted) {
                          setState(
                            () => due = RiyadhDate.calendarDayAsUtcMidnight(d),
                          );
                        }
                      },
                child: Text(
                  due == null
                      ? 'اختر تاريخ الاستحقاق'
                      : RiyadhDate.formatIsoDateOnly(due!),
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed:
                  (busy || (!isBill && _hasFeeAmbiguity && !feeAmbiguityConfirmed))
                  ? null
                  : () => decide(true),
              child: Text(
                kind == 'DUE'
                    ? 'موافقة • إضافة التزام دون خصم'
                    : credits.contains(kind)
                    ? 'موافقة • إضافة دخل'
                    : 'موافقة • تسجيل مصروف',
              ),
            ),
            TextButton(
              onPressed: busy ? null : () => decide(false),
              child: const Text('رفض الإضافة'),
            ),
          ],
        ),
      ),
    );
  }
}
