import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile/l10n/app_localizations.dart';
import '../../../core/money/sar_money.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/mizan_app_bar.dart';
import '../../../shared/widgets/mizan_button.dart';
import '../../../shared/widgets/mizan_category_icon.dart';
import '../../../shared/widgets/mizan_text_field.dart';
import '../../budgets/presentation/budget_provider.dart';
import '../../home/presentation/dashboard_provider.dart';
import '../data/models/transaction_model.dart';
import 'transactions_provider.dart';

class AddTransactionScreen extends ConsumerStatefulWidget {
  final DateTime Function()? nowProvider;

  const AddTransactionScreen({super.key, this.nowProvider});

  @override
  ConsumerState<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends ConsumerState<AddTransactionScreen> {
  int _transactionType = TransactionTypeCode.purchase; // 0 = Expense, 11 = Deposit (Income)
  final _amountController = TextEditingController();
  final _merchantController = TextEditingController();
  final _notesController = TextEditingController();
  String _selectedCategory = 'food';
  bool _isLoading = false;
  bool _isConflictState = false;
  bool _hasUnconfirmedSubmission = false;
  bool _editedAfterUnconfirmedSave = false;
  String? _errorMessage;
  String? _draftReferenceNumber;
  String? _draftTransactionDateIso;
  Map<String, dynamic>? _frozenDraftPayload;

  static int _draftSequence = 0;

  final List<Map<String, String>> _categories = const [
    {'key': 'food', 'nameAr': 'مطاعم ومقاهي', 'nameEn': 'Food & Drinks', 'icon': 'restaurant', 'color': '#F59E0B'},
    {'key': 'groceries', 'nameAr': 'بقالة ومواد', 'nameEn': 'Groceries', 'icon': 'local_grocery_store', 'color': '#10B981'},
    {'key': 'transport', 'nameAr': 'مواصلات ونقل', 'nameEn': 'Transport', 'icon': 'directions_car', 'color': '#6366F1'},
    {'key': 'shopping', 'nameAr': 'تسوق ومستلزمات', 'nameEn': 'Shopping', 'icon': 'shopping_bag', 'color': '#EC4899'},
    {'key': 'bills', 'nameAr': 'فواتير وخدمات', 'nameEn': 'Bills', 'icon': 'bolt', 'color': '#EAB308'},
    {'key': 'health', 'nameAr': 'صحة وصيدليات', 'nameEn': 'Health', 'icon': 'medical_services', 'color': '#EF4444'},
    {'key': 'entertainment', 'nameAr': 'ترفيه وأنشطة', 'nameEn': 'Entertainment', 'icon': 'movie', 'color': '#8B5CF6'},
    {'key': 'other', 'nameAr': 'أخرى', 'nameEn': 'Other', 'icon': 'more_horiz', 'color': '#6B7280'},
  ];

  bool get _isExpense =>
      TransactionModel.directionForType(_transactionType).code == 'OUT';

  @override
  void dispose() {
    _amountController.dispose();
    _merchantController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String _unconfirmedEditWarning(bool isArabic) {
    return isArabic
        ? 'تحذير: نتيجة الحفظ السابق غير مؤكدة وقد تكون العملية مسجّلة مسبقاً على الخادم. راجع قائمة العمليات أولاً لتجنب الخصم المزدوج قبل إرسال عملية معدّلة.'
        : 'Warning: the previous save outcome is unconfirmed and may already be recorded on the server. Review your transactions first to avoid a duplicate debit before submitting edited details.';
  }

  /// Handles user edits to any draft field.
  ///
  /// If a previous POST was sent and its outcome is still unconfirmed
  /// (FIN-025), editing MUST NOT silently drop the unconfirmed state and post a
  /// second debit. Instead, warn immediately and require explicit confirmation
  /// before creating a new reference.
  void _onDraftFieldEdited() {
    if (_hasUnconfirmedSubmission) {
      final isArabic = Localizations.localeOf(context).languageCode == 'ar';
      setState(() {
        _editedAfterUnconfirmedSave = true;
        _isConflictState = false;
        _errorMessage = _unconfirmedEditWarning(isArabic);
      });
      return;
    }

    _draftReferenceNumber = null;
    _draftTransactionDateIso = null;
    _frozenDraftPayload = null;
    if (_isConflictState || _errorMessage != null) {
      setState(() {
        _isConflictState = false;
        _errorMessage = null;
      });
    }
  }

  /// Allocates a stable `(referenceNumber, transactionDate)` pair once for the
  /// current unedited draft so retries after a lost response send the exact
  /// same identity (FIN-018).
  ({String referenceNumber, String transactionDateIso}) _ensureDraftIdentity() {
    if (_draftReferenceNumber != null && _draftTransactionDateIso != null) {
      return (
        referenceNumber: _draftReferenceNumber!,
        transactionDateIso: _draftTransactionDateIso!,
      );
    }
    final nowUtc = (widget.nowProvider ?? DateTime.now)().toUtc();
    _draftSequence += 1;
    _draftReferenceNumber =
        'manual-${nowUtc.millisecondsSinceEpoch}-$_draftSequence';
    _draftTransactionDateIso = nowUtc.toIso8601String();
    return (
      referenceNumber: _draftReferenceNumber!,
      transactionDateIso: _draftTransactionDateIso!,
    );
  }

  Future<String?> _resolvePrimaryWalletId(Dio dio) async {
    final res = await dio.get('/wallets');
    final data = res.data;
    if (data is List && data.isNotEmpty) {
      final first = data.first;
      if (first is Map<String, dynamic>) {
        final id = first['id']?.toString();
        if (id != null && id.isNotEmpty) return id;
      }
    }
    return null;
  }

  Future<String?> _resolveCategoryId(Dio dio, String categoryKey) async {
    try {
      final res = await dio.get('/categories');
      final data = res.data;
      if (data is List) {
        for (final item in data) {
          if (item is Map<String, dynamic>) {
            final key = item['key']?.toString().toLowerCase();
            if (key == categoryKey.toLowerCase()) {
              final id = item['id']?.toString();
              if (id != null && id.isNotEmpty) return id;
            }
          }
        }
      }
    } catch (_) {
      // Category resolution is optional; server accepts null categoryId.
    }
    return null;
  }

  bool _isConflictError(Object error) {
    return error is DioException && error.response?.statusCode == 409;
  }

  bool _isDefinitiveNonMutatingReject(Object error) {
    if (error is! DioException) return false;
    final code = error.response?.statusCode;
    return code == 400 || code == 401 || code == 403 || code == 422;
  }

  void _refreshAndReviewTransactions() {
    ref.invalidate(walletsProvider);
    ref.invalidate(transactionsProvider);
    ref.invalidate(dashboardProvider);
    ref.invalidate(budgetsProvider);
    Navigator.of(context).maybePop(false);
  }

  Future<bool> _confirmNewSaveAfterUnconfirmed(bool isArabic) async {
    final action = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(
          isArabic ? 'تحذير من خصم مزدوج محتمل' : 'Possible Duplicate Transaction',
        ),
        content: Text(
          isArabic
              ? 'محاولة الحفظ السابقة لم تؤكَّد نتيجتها من الخادم وقد تكون مسجّلة مسبقاً. إرسال التعديل الآن سينشئ عملية جديدة بمرجع مختلف وقد يؤدي إلى خصم مزدوج.\n\nيُنصح بمراجعة قائمة العمليات أولاً.'
              : 'The previous save attempt was not confirmed by the server and may already be recorded. Submitting edited details now will create a new transaction with a new reference and may cause a duplicate debit.\n\nPlease review your transactions first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('review'),
            child: Text(isArabic ? 'مراجعة العمليات' : 'Review Transactions'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('cancel'),
            child: Text(isArabic ? 'إلغاء' : 'Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.dangerRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop('confirm_new'),
            child: Text(isArabic ? 'تأكيد إرسال عملية جديدة' : 'Confirm New Save'),
          ),
        ],
      ),
    );

    if (!mounted) return false;
    if (action == 'review') {
      _refreshAndReviewTransactions();
      return false;
    }
    if (action == 'confirm_new') {
      setState(() {
        _hasUnconfirmedSubmission = false;
        _editedAfterUnconfirmedSave = false;
        _draftReferenceNumber = null;
        _draftTransactionDateIso = null;
        _frozenDraftPayload = null;
        _isConflictState = false;
        _errorMessage = null;
      });
      return true;
    }
    return false;
  }

  String _describeFailure(Object error, bool isArabic) {
    if (error is DioException) {
      final code = error.response?.statusCode;
      if (code == 401 || code == 403) {
        return isArabic
            ? 'انتهت الجلسة أو لا توجد صلاحية. يرجى تسجيل الدخول والمحاولة مجدداً.'
            : 'Session expired or unauthorized. Please sign in and retry.';
      }
      if (code == 409) {
        return isArabic
            ? 'تعارض في الحفظ (409): قد تكون هذه العملية مسجّلة مسبقاً بنفس المرجع. لم تتم إعادة الإرسال تلقائياً؛ يرجى مراجعة قائمة العمليات أولاً.'
            : 'Save conflict (409): this transaction reference may already be recorded. Automatic resubmission was stopped; please review your transactions first.';
      }
      if (code == 400 || code == 422) {
        return isArabic
            ? 'بيانات العملية غير مقبولة من الخادم. راجع المدخلات وأعد المحاولة.'
            : 'Transaction data was rejected. Review inputs and retry.';
      }
    }
    return isArabic
        ? 'تعذر تأكيد حفظ العملية عبر الخادم وقد تكون مسجّلة مسبقاً. تم الاحتفاظ بمرجع المسودة لإعادة المحاولة بأمان، أو راجع العمليات قبل التعديل.'
        : 'Could not confirm saving with the server — this transaction may already be recorded. Your draft reference was preserved for safe retry, or review transactions before editing.';
  }

  Future<void> _save() async {
    if (_isLoading || _isConflictState) return;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';

    // FIN-025: Prevent silent second debit when editing an unconfirmed draft.
    if (_hasUnconfirmedSubmission && _editedAfterUnconfirmedSave) {
      final confirmed = await _confirmNewSaveAfterUnconfirmed(isArabic);
      if (!confirmed || !mounted) return;
    }

    final amountMinor = SarMoney.tryParseStrictInputMinor(_amountController.text);
    if (amountMinor == null || amountMinor <= 0 || amountMinor > 99999999999) {
      setState(() {
        _errorMessage = isArabic
            ? 'أدخل مبلغاً صحيحاً أكبر من صفر (بحد أقصى خانتين عشريتين).'
            : 'Enter a valid amount greater than zero (up to 2 decimal places).';
      });
      return;
    }

    final merchant = _merchantController.text.trim();
    if (merchant.isEmpty) {
      setState(() {
        _errorMessage = isArabic
            ? 'يرجى إدخال اسم الجهة أو التاجر.'
            : 'Please enter the merchant or description.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _isConflictState = false;
    });

    bool postDispatched = false;
    try {
      final dio = ref.read(dioProvider);
      Map<String, dynamic> payload;
      if (_frozenDraftPayload != null) {
        // Reuse the exact frozen POST payload across lost-reply retries so
        // referenceNumber, transactionDate, walletId, and categoryId remain
        // byte-for-byte identical even if auxiliary endpoints fail later.
        payload = Map<String, dynamic>.from(_frozenDraftPayload!);
      } else {
        final walletId = await _resolvePrimaryWalletId(dio);
        if (walletId == null) {
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            _errorMessage = isArabic
                ? 'لا توجد محفظة نشطة مرتبطة بحسابك لحفظ العملية.'
                : 'No active wallet found for your account.';
          });
          return;
        }

        final categoryId = await _resolveCategoryId(dio, _selectedCategory);
        final identity = _ensureDraftIdentity();
        final notes = _notesController.text.trim();

        payload = <String, dynamic>{
          'walletId': walletId,
          'transactionType': _transactionType,
          'amount': SarMoney.toApiJsonNumber(amountMinor),
          'currency': 'SAR',
          'merchant': merchant,
          'categoryId': categoryId,
          'transactionDate': identity.transactionDateIso,
          if (notes.isNotEmpty) 'notes': notes,
          'referenceNumber': identity.referenceNumber,
        };
        _frozenDraftPayload = Map<String, dynamic>.from(payload);
      }

      postDispatched = true;
      await dio.post('/transactions', data: payload);

      _draftReferenceNumber = null;
      _draftTransactionDateIso = null;
      _frozenDraftPayload = null;
      _hasUnconfirmedSubmission = false;
      _editedAfterUnconfirmedSave = false;
      ref.invalidate(walletsProvider);
      ref.invalidate(transactionsProvider);
      ref.invalidate(dashboardProvider);
      ref.invalidate(budgetsProvider);

      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isArabic ? 'تم حفظ العملية بنجاح' : 'Transaction saved successfully',
          ),
          backgroundColor: AppColors.primaryDeepGreen,
        ),
      );
      Navigator.of(context).maybePop(true);
    } catch (e) {
      final isConflict = _isConflictError(e);
      final isDefinitiveReject = _isDefinitiveNonMutatingReject(e);
      if (isConflict) {
        // Refresh cached server data without auto-retrying so the user can
        // inspect whether the earlier attempt was already committed (FIN-018).
        ref.invalidate(walletsProvider);
        ref.invalidate(transactionsProvider);
        ref.invalidate(dashboardProvider);
        ref.invalidate(budgetsProvider);
      }
      if (isDefinitiveReject) {
        _frozenDraftPayload = null;
      }
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isConflictState = isConflict;
        if (postDispatched && !isConflict && !isDefinitiveReject) {
          _hasUnconfirmedSubmission = true;
          _editedAfterUnconfirmedSave = false;
        } else if (isDefinitiveReject) {
          _hasUnconfirmedSubmission = false;
          _editedAfterUnconfirmedSave = false;
        }
        _errorMessage = _describeFailure(e, isArabic);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';

    return Scaffold(
      appBar: MizanAppBar(title: l10n.addTransaction),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Segmented Type Selector
              Row(
                children: [
                  Expanded(
                    child: _TypeButton(
                      label: l10n.expense,
                      isSelected: _isExpense,
                      activeColor: AppColors.dangerRed,
                      onTap: _isLoading
                          ? null
                          : () {
                              if (_transactionType == TransactionTypeCode.purchase) {
                                return;
                              }
                              setState(() {
                                _transactionType = TransactionTypeCode.purchase;
                              });
                              _onDraftFieldEdited();
                            },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _TypeButton(
                      label: l10n.income,
                      isSelected: !_isExpense,
                      activeColor: AppColors.accentBrightGreen,
                      onTap: _isLoading
                          ? null
                          : () {
                              if (_transactionType == TransactionTypeCode.deposit) {
                                return;
                              }
                              setState(() {
                                _transactionType = TransactionTypeCode.deposit;
                              });
                              _onDraftFieldEdited();
                            },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              if (_errorMessage != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.dangerRed.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.dangerRed.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.error_outline,
                            color: AppColors.dangerRed,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                color: AppColors.dangerRed,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 8,
                        children: [
                          if (_isConflictState || _hasUnconfirmedSubmission)
                            TextButton.icon(
                              onPressed: _isLoading
                                  ? null
                                  : _refreshAndReviewTransactions,
                              icon: const Icon(Icons.list_alt_outlined, size: 16),
                              label: Text(
                                isArabic ? 'مراجعة العمليات' : 'Review Transactions',
                              ),
                            ),
                          if (!_isConflictState && !_editedAfterUnconfirmedSave)
                            TextButton.icon(
                              onPressed: _isLoading ? null : _save,
                              icon: const Icon(Icons.refresh, size: 16),
                              label: Text(isArabic ? 'إعادة المحاولة' : 'Retry'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Large Numeric Amount Input
              Center(
                child: Column(
                  children: [
                    IntrinsicWidth(
                      child: TextField(
                        controller: _amountController,
                        enabled: !_isLoading,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^[0-9٠-٩۰-۹]+[.,٫]?[0-9٠-٩۰-۹]{0,2}'),
                          ),
                        ],
                        autofocus: true,
                        textAlign: TextAlign.center,
                        onChanged: (_) => _onDraftFieldEdited(),
                        style: TextStyle(
                          fontSize: 42,
                          fontWeight: FontWeight.bold,
                          color: _isExpense
                              ? AppColors.dangerRed
                              : AppColors.accentBrightGreen,
                        ),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          hintText: '0.00',
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.currencySar,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),

              // Merchant Field
              MizanTextField(
                controller: _merchantController,
                label: l10n.merchant,
                hint: isArabic ? 'البيك، جرير، أوبر...' : 'Merchant or description...',
                prefixIcon: const Icon(Icons.storefront_outlined, size: 20),
                onChanged: (_) => _onDraftFieldEdited(),
              ),
              const SizedBox(height: 20),

              // Category Picker Header
              Text(
                l10n.category,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),

              // Categories Grid/Chips
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _categories.map((cat) {
                  final isSelected = _selectedCategory == cat['key'];
                  return ChoiceChip(
                    avatar: MizanCategoryIcon(
                      iconKey: cat['icon'],
                      colorHex: cat['color'],
                      size: 24,
                    ),
                    label: Text(isArabic ? cat['nameAr']! : cat['nameEn']!),
                    selected: isSelected,
                    selectedColor: AppColors.primaryDeepGreen.withValues(alpha: 0.18),
                    onSelected: _isLoading
                        ? null
                        : (selected) {
                            final nextKey = cat['key']!;
                            if (selected && _selectedCategory != nextKey) {
                              setState(() {
                                _selectedCategory = nextKey;
                              });
                              _onDraftFieldEdited();
                            }
                          },
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),

              // Notes Field
              MizanTextField(
                controller: _notesController,
                label: l10n.notes,
                hint: l10n.optional,
                prefixIcon: const Icon(Icons.edit_note_outlined, size: 20),
                maxLines: 2,
                onChanged: (_) => _onDraftFieldEdited(),
              ),
              const SizedBox(height: 32),

              // Save Button
              SizedBox(
                width: double.infinity,
                height: 52,
                child: MizanButton(
                  text: l10n.save,
                  isLoading: _isLoading,
                  onPressed: (_isLoading || _isConflictState) ? null : _save,
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypeButton extends StatelessWidget {
  final String label;
  final bool isSelected;
  final Color activeColor;
  final VoidCallback? onTap;

  const _TypeButton({
    required this.label,
    required this.isSelected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? activeColor.withValues(alpha: 0.15)
              : (isDark ? AppColors.darkSurface : Colors.grey.shade100),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? activeColor : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isSelected ? activeColor : (isDark ? Colors.white70 : Colors.black87),
            ),
          ),
        ),
      ),
    );
  }
}
