import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/models/ai_models.dart';

class StructuredAICardWidget extends StatelessWidget {
  final StructuredAICardModel card;
  final Function(String query)? onQuickQuery;

  const StructuredAICardWidget({
    super.key,
    required this.card,
    this.onQuickQuery,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';

    switch (card.cardType) {
      case 'LoanScenarioCard':
        return _buildLoanScenarioCard(context, isDark, isArabic);
      case 'PurchaseScenarioCard':
        return _buildPurchaseScenarioCard(context, isDark, isArabic);
      case 'CommitmentCard':
        return _buildCommitmentCard(context, isDark, isArabic);
      case 'BudgetPlanCard':
      case 'SuggestedPlanCard':
      case 'BudgetComparisonCard':
        return _buildBudgetPlanCard(context, isDark, isArabic);
      case 'ForecastCard':
        return _buildForecastCard(context, isDark, isArabic);
      case 'RiskCard':
        return _buildRiskCard(context, isDark, isArabic);
      case 'MoneySummaryCard':
      default:
        return _buildMoneySummaryCard(context, isDark, isArabic);
    }
  }

  String _cardTitle(bool isArabic) {
    final preferred = isArabic ? card.titleAr : card.titleEn;
    if (preferred.trim().isNotEmpty) return preferred;
    final fallback = isArabic ? card.titleEn : card.titleAr;
    return fallback.trim().isNotEmpty
        ? fallback
        : (isArabic ? 'بطاقة تحليل مالي' : 'Financial Analysis Card');
  }

  Widget _unavailableNotice(bool isDark, bool isArabic) {
    return Text(
      isArabic
          ? 'بيانات هذه البطاقة غير مكتملة أو غير متاحة حالياً.'
          : 'Card details are incomplete or currently unavailable.',
      style: TextStyle(
        fontSize: 12,
        color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
      ),
    );
  }

  Widget _buildCardContainer({
    required BuildContext context,
    required bool isDark,
    required IconData icon,
    required String title,
    required Widget content,
    List<Widget>? actions,
    Color? borderColor,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF23322A) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: borderColor ?? AppColors.primaryDeepGreen.withValues(alpha: 0.2),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.primaryDeepGreen, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
              ),
            ],
          ),
          const Divider(height: 16),
          content,
          if (actions != null && actions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                for (int i = 0; i < actions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: actions[i]),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLoanScenarioCard(BuildContext context, bool isDark, bool isArabic) {
    final loanAmt = card.data['loanAmount'];
    final installment = card.data['monthlyInstallment'];
    final existingCommitments = card.data['existingCommitments'];
    final newTotalCommitments = card.data['newTotalCommitments'];
    final dti = card.data['commitmentRatioAfter'];
    final rating = isArabic
        ? (card.data['ratingAr'] ?? card.data['ratingEn'])
        : (card.data['ratingEn'] ?? card.data['ratingAr']);

    final rows = <Widget>[
      if (loanAmt != null)
        _rowItem(isArabic ? 'مبلغ التمويل' : 'Loan Amount', '$loanAmt ر.س', isDark),
      if (installment != null)
        _rowItem(isArabic ? 'القسط الشهري' : 'Monthly Installment', '$installment ر.س', isDark, isHighlight: true),
      if (existingCommitments != null)
        _rowItem(isArabic ? 'الالتزامات الحالية' : 'Current Commitments', '$existingCommitments ر.س', isDark),
      if (newTotalCommitments != null)
        _rowItem(isArabic ? 'بعد إضافة القرض' : 'After Loan', '$newTotalCommitments ر.س', isDark),
      if (dti != null)
        _rowItem(isArabic ? 'نسبة الالتزامات (DTI)' : 'Commitment Ratio', '$dti%', isDark),
    ];

    return _buildCardContainer(
      context: context,
      isDark: isDark,
      icon: Icons.account_balance,
      title: _cardTitle(isArabic),
      borderColor: Colors.amber.shade700.withValues(alpha: 0.4),
      content: rows.isEmpty && rating == null
          ? _unavailableNotice(isDark, isArabic)
          : Column(
              children: [
                ...rows,
                if (rating != null && rating.toString().trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isArabic ? 'التقييم المالي للأثر:' : 'Impact Rating:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.amber.shade700, width: 1),
                        ),
                        child: Text(
                          '$rating',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.amber.shade300 : Colors.amber.shade900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
      actions: [
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primaryDeepGreen,
            side: const BorderSide(color: AppColors.primaryDeepGreen),
            padding: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onPressed: () {
            context.push(AppRoutes.commitments);
          },
          child: Text(isArabic ? 'دراسة تفصيلية' : 'Detailed Study', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryDeepGreen,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onPressed: () {
            onQuickQuery?.call(isArabic ? 'طيب لو كان القسط 1000 ريال؟' : 'What if installment is 1000 SAR?');
          },
          child: Text(isArabic ? 'مقارنة قسط آخر' : 'Compare Another', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _buildPurchaseScenarioCard(BuildContext context, bool isDark, bool isArabic) {
    final item = card.data['itemName'];
    final amount = card.data['purchaseAmount'];
    final availBefore = card.data['availableBefore'];
    final availAfter = card.data['availableAfter'];
    final currDaily = card.data['currentDailySpend'];
    final newDaily = card.data['newDailySpend'];
    final rating = isArabic
        ? (card.data['feasibilityRatingAr'] ?? card.data['feasibilityRatingEn'])
        : (card.data['feasibilityRatingEn'] ?? card.data['feasibilityRatingAr']);

    final rows = <Widget>[
      if (item != null && item.toString().trim().isNotEmpty)
        _rowItem(isArabic ? 'السلعة / الغرض' : 'Item / Purpose', item.toString(), isDark),
      if (amount != null)
        _rowItem(isArabic ? 'قيمة الشراء' : 'Purchase Price', '$amount ر.س', isDark),
      if (availBefore != null)
        _rowItem(isArabic ? 'المتاح قبل الشراء' : 'Available Before', '$availBefore ر.س', isDark),
      if (availAfter != null)
        _rowItem(isArabic ? 'المتاح بعد الشراء' : 'Available After', '$availAfter ر.س', isDark, isHighlight: true),
      if (currDaily != null)
        _rowItem(isArabic ? 'سقف الصرف اليومي الحالي' : 'Current Daily Pace', '$currDaily ر.س/يوم', isDark),
      if (newDaily != null)
        _rowItem(isArabic ? 'سقف الصرف اليومي الجديد' : 'New Daily Pace', '$newDaily ر.س/يوم', isDark),
    ];

    return _buildCardContainer(
      context: context,
      isDark: isDark,
      icon: Icons.shopping_bag_outlined,
      title: _cardTitle(isArabic),
      content: rows.isEmpty && rating == null
          ? _unavailableNotice(isDark, isArabic)
          : Column(
              children: [
                ...rows,
                if (rating != null && rating.toString().trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isArabic ? 'تقييم إمكانية الشراء:' : 'Feasibility Rating:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.primaryDeepGreen.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.primaryDeepGreen, width: 1),
                        ),
                        child: Text(
                          '$rating',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryDeepGreen,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
      actions: [
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primaryDeepGreen,
            side: const BorderSide(color: AppColors.primaryDeepGreen),
            padding: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onPressed: () {
            onQuickQuery?.call(isArabic ? 'هل الأفضل أقسط المبلغ؟' : 'Is it better to pay in installments?');
          },
          child: Text(isArabic ? 'هل أقسطه؟' : 'Installment Option?', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _buildCommitmentCard(BuildContext context, bool isDark, bool isArabic) {
    final total = card.data['totalAmount'];
    final count = card.data['count'];
    final avail = card.data['availableAfter'];

    final rows = <Widget>[
      if (count != null)
        _rowItem(isArabic ? 'عدد الالتزامات المتبقية' : 'Remaining Count', '$count', isDark),
      if (total != null)
        _rowItem(isArabic ? 'إجمالي المبالغ المستحقة' : 'Total Obligations', '$total ر.س', isDark, isHighlight: true),
      if (avail != null)
        _rowItem(isArabic ? 'السيولة المتاحة بعد الحجز' : 'Liquidity After', '$avail ر.س', isDark),
    ];

    return _buildCardContainer(
      context: context,
      isDark: isDark,
      icon: Icons.assignment_outlined,
      title: _cardTitle(isArabic),
      content: rows.isEmpty
          ? _unavailableNotice(isDark, isArabic)
          : Column(children: rows),
      actions: [
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryDeepGreen,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onPressed: () => context.push(AppRoutes.commitments),
          child: Text(isArabic ? 'عرض جدول الالتزامات' : 'View Commitments', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _buildBudgetPlanCard(BuildContext context, bool isDark, bool isArabic) {
    final income = card.data['income'] ?? card.data['salary'];
    final commitments = card.data['commitments'] ?? card.data['commitmentsTotal'];
    final savings = card.data['savings'] ?? card.data['monthlySavings'] ?? card.data['savingsAmount'];
    final emergency = card.data['emergency'] ?? card.data['reserveBuffer'];
    final avail = card.data['availableToSpend'] ?? card.data['discretionarySpending'];
    final daily = card.data['safeDailySpend'] ?? card.data['dailyLimit'];

    final rows = <Widget>[
      if (income != null)
        _rowItem(isArabic ? 'الدخل الشهري' : 'Monthly Income', '$income ر.س', isDark),
      if (commitments != null)
        _rowItem(isArabic ? 'حجز الالتزامات' : 'Ring-fenced Commitments', '$commitments ر.س', isDark),
      if (savings != null)
        _rowItem(isArabic ? 'ادخار شهري مستهدف' : 'Target Savings', '$savings ر.س', isDark),
      if (emergency != null)
        _rowItem(isArabic ? 'صندوق الطوارئ' : 'Emergency Buffer', '$emergency ر.س', isDark),
      if (avail != null)
        _rowItem(isArabic ? 'المتاح للصرف' : 'Available to Spend', '$avail ر.س', isDark, isHighlight: true),
      if (daily != null)
        _rowItem(isArabic ? 'سقف الصرف اليومي الآمن' : 'Safe Daily Pace', '$daily ر.س/يومي', isDark),
    ];

    return _buildCardContainer(
      context: context,
      isDark: isDark,
      icon: Icons.calendar_today_outlined,
      title: _cardTitle(isArabic),
      content: rows.isEmpty
          ? _unavailableNotice(isDark, isArabic)
          : Column(children: rows),
    );
  }

  Widget _buildForecastCard(BuildContext context, bool isDark, bool isArabic) {
    final low = card.data['low'];
    final exp = card.data['expected'];
    final high = card.data['high'];
    final conf = card.data['confidence'] ?? card.data['confidencePercent'];

    final rows = <Widget>[
      if (low != null)
        _rowItem(isArabic ? 'الحد الأدنى' : 'Low Bound', '$low ر.س', isDark),
      if (exp != null)
        _rowItem(isArabic ? 'الرصيد المتوقع' : 'Expected Balance', '$exp ر.س', isDark, isHighlight: true),
      if (high != null)
        _rowItem(isArabic ? 'الحد الأعلى' : 'High Bound', '$high ر.س', isDark),
      if (conf != null)
        _rowItem(isArabic ? 'نسبة الثقة' : 'Confidence Level', '$conf%', isDark),
    ];

    return _buildCardContainer(
      context: context,
      isDark: isDark,
      icon: Icons.trending_up,
      title: _cardTitle(isArabic),
      content: rows.isEmpty
          ? _unavailableNotice(isDark, isArabic)
          : Column(children: rows),
    );
  }

  Widget _buildRiskCard(BuildContext context, bool isDark, bool isArabic) {
    final dti = card.data['newDti'] ?? card.data['projectedDti'];
    final safe = card.data['safeThreshold'] ?? card.data['recommendedMax'];
    final rating = card.data['riskLevel'] ?? card.data['rating'];

    final rows = <Widget>[
      if (dti != null)
        _rowItem(isArabic ? 'نسبة الالتزامات' : 'Commitment Ratio', '$dti', isDark),
      if (safe != null)
        _rowItem(isArabic ? 'الحد الآمن الموصى به' : 'Safe Benchmark', '$safe', isDark),
      if (rating != null)
        _rowItem(isArabic ? 'مستوى الضغط المالي' : 'Pressure Rating', '$rating', isDark, isHighlight: true),
    ];

    return _buildCardContainer(
      context: context,
      isDark: isDark,
      icon: Icons.shield_outlined,
      title: _cardTitle(isArabic),
      borderColor: Colors.orange.shade700.withValues(alpha: 0.35),
      content: rows.isEmpty
          ? _unavailableNotice(isDark, isArabic)
          : Column(children: rows),
    );
  }

  Widget _buildMoneySummaryCard(BuildContext context, bool isDark, bool isArabic) {
    final balance = card.data['currentBalance'];
    final available = card.data['availableToSpend'];
    final commitments = card.data['commitments'] ?? card.data['reservedCommitments'];

    final rows = <Widget>[
      if (balance != null)
        _rowItem(isArabic ? 'الرصيد الحالي' : 'Current Balance', '$balance ر.س', isDark),
      if (commitments != null)
        _rowItem(isArabic ? 'الالتزامات المحجوزة' : 'Reserved Commitments', '$commitments ر.س', isDark),
      if (available != null)
        _rowItem(isArabic ? 'المتاح للصرف' : 'Available to Spend', '$available ر.س', isDark, isHighlight: true),
    ];

    return _buildCardContainer(
      context: context,
      isDark: isDark,
      icon: Icons.account_balance_wallet_outlined,
      title: _cardTitle(isArabic),
      content: rows.isEmpty
          ? _unavailableNotice(isDark, isArabic)
          : Column(children: rows),
    );
  }

  Widget _rowItem(String label, String value, bool isDark, {bool isHighlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: isHighlight
                  ? AppColors.primaryDeepGreen
                  : (isDark ? Colors.white : AppColors.lightTextPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
