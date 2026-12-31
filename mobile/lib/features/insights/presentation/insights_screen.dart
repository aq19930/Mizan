import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/mizan_card.dart';
import '../data/models/ai_models.dart';
import 'ai_providers.dart';

class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  int _timelineSelectedMonths = 6;
  String _selectedWhatIfType = 'MajorPurchase';
  final double _whatIfAmount = 4500;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final summaryAsync = ref.watch(analysisSummaryProvider);
    final loanState = ref.watch(loanScenarioProvider);
    final whatIfState = ref.watch(whatIfProvider);

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBackground : AppColors.creamBackground,
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.auto_awesome, color: AppColors.accentBrightGreen, size: 20),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                isArabic ? 'التحليل المالي الذكي' : 'AI Insights',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        centerTitle: true,
        backgroundColor: isDark ? AppColors.darkBackground : AppColors.creamBackground,
        elevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Center(
              child: Stack(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: isDark ? Colors.white12 : const Color(0xFFE5DECE)),
                    ),
                    child: Icon(Icons.notifications_none_rounded, size: 20, color: isDark ? Colors.white : AppColors.darkText),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: AppColors.accentBrightGreen,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: summaryAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.primaryDeepGreen),
        ),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.cloud_off_outlined, size: 48, color: Colors.orange),
                const SizedBox(height: 12),
                Text(
                  isArabic ? 'التحليل المالي غير متاح حالياً' : 'Financial analysis is currently unavailable',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 8),
                Text(
                  isArabic
                      ? 'تعذر جلب بيانات التحليل المكتملة من الخادم. لن يتم عرض أرقام تقديرية غير موثقة.'
                      : 'Could not load complete analysis data from the server. No placeholder figures are shown.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryDeepGreen,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    ref.invalidate(analysisSummaryProvider);
                    ref.read(loanScenarioProvider.notifier).calculate();
                    ref.read(whatIfProvider.notifier).simulate();
                  },
                  child: Text(isArabic ? 'إعادة المحاولة' : 'Retry'),
                ),
              ],
            ),
          ),
        ),
        data: (summary) {
          return RefreshIndicator(
            color: AppColors.primaryDeepGreen,
            onRefresh: () async {
              ref.invalidate(analysisSummaryProvider);
              await ref.read(analysisSummaryProvider.future);
            },
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Financial Health Score
                  _buildHealthScoreSection(summary.health, isDark, isArabic),
                  const SizedBox(height: 14),

                  // 2. AI Summary
                  _buildAiSummarySection(summary, isDark, isArabic),
                  const SizedBox(height: 14),

                  // 3. Available to Spend & Liquidity
                  _buildAvailableToSpendSection(summary.forecast, isDark, isArabic),
                  const SizedBox(height: 14),

                  // 4. Month-End Forecast
                  _buildForecastSection(summary.forecast, isDark, isArabic),
                  const SizedBox(height: 14),

                  // 5. Income vs Spending (strictly server-provided fields)
                  _buildIncomeVsSpendingSection(summary.forecast, isDark, isArabic),
                  const SizedBox(height: 14),

                  // 6. Commitment Schedule Table
                  _buildCommitmentScheduleSection(summary.commitments, isDark, isArabic),
                  const SizedBox(height: 14),

                  // 7. Commitment Timeline & Upcoming Pressure
                  _buildTimelineSection(summary.commitments, isDark, isArabic),
                  const SizedBox(height: 14),

                  // 8. Safe Daily Spending & Server-backed Optimization
                  _buildBudgetOptimizationSection(summary.safeDailySpending, isDark, isArabic),
                  const SizedBox(height: 14),

                  // 9. Loan Scenario Analyzer
                  _buildLoanAnalyzerSection(loanState, isDark, isArabic),
                  const SizedBox(height: 14),

                  // 10. What-If Lab
                  _buildWhatIfLabSection(whatIfState, isDark, isArabic),
                  const SizedBox(height: 14),

                  // 11. Regulatory Financial Disclaimer
                  _buildDisclaimerSection(isDark, isArabic),
                  const SizedBox(height: 30),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // 1. Health Score Section
  Widget _buildHealthScoreSection(FinancialHealthModel health, bool isDark, bool isArabic) {
    return MizanCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  isArabic ? 'مؤشر الصحة المالية' : 'Financial Health Score',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.accentBrightGreen.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isArabic ? health.statusAr : health.statusEn,
                  style: const TextStyle(
                    color: AppColors.primaryDeepGreen,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 76,
                    height: 76,
                    child: CircularProgressIndicator(
                      value: (health.score / 100.0).clamp(0.0, 1.0),
                      strokeWidth: 8,
                      backgroundColor: Colors.grey.shade200,
                      color: health.score >= 80 ? AppColors.accentBrightGreen : AppColors.primaryDeepGreen,
                    ),
                  ),
                  Text(
                    '${health.score}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 24),
                  ),
                ],
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Text(
                  isArabic ? health.summaryAr : health.summaryEn,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white70 : Colors.black87,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          if (health.factors.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 8),
            for (final factor in health.factors)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            isArabic ? factor.nameAr : factor.nameEn,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${factor.score.toInt()}% (${isArabic ? factor.statusAr : factor.statusEn})',
                          style: const TextStyle(fontSize: 11, color: AppColors.primaryDeepGreen, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (factor.score / 100).clamp(0.0, 1.0),
                        minHeight: 5,
                        backgroundColor: isDark ? Colors.white10 : Colors.grey.shade200,
                        color: AppColors.primaryDeepGreen,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  // 2. AI Summary Section
  Widget _buildAiSummarySection(AnalysisSummaryModel summary, bool isDark, bool isArabic) {
    final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(summary.lastUpdated);
    final summaryText = isArabic ? summary.aiAnalysisTextAr : summary.aiAnalysisTextEn;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F4D3A), Color(0xFF1B6B52)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDeepGreen.withValues(alpha: 0.2),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.auto_awesome, color: AppColors.accentBrightGreen, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isArabic ? 'التحليل المالي الذكي' : 'AI Financial Summary',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                dateStr,
                style: const TextStyle(color: Colors.white54, fontSize: 10),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            summaryText.trim().isNotEmpty
                ? summaryText
                : (isArabic ? 'لا يوجد ملخص نصي متاح حالياً.' : 'No summary narrative is currently available.'),
            style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.45),
          ),
        ],
      ),
    );
  }

  // 3. Available to Spend & Liquidity
  Widget _buildAvailableToSpendSection(FinancialForecastModel forecast, bool isDark, bool isArabic) {
    final available = forecast.currentBalance - forecast.upcomingCommitments;

    return MizanCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isArabic ? 'السيولة المتاحة بعد حجز الالتزامات' : 'Available After Commitments',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _buildMetricCol(
                  isArabic ? 'الرصيد الفعلي' : 'Current Balance',
                  '${forecast.currentBalance.toStringAsFixed(2)} ر.س',
                  Colors.grey.shade700,
                ),
              ),
              const Text(' - ', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              Expanded(
                child: _buildMetricCol(
                  isArabic ? 'التزامات قادمة' : 'Commitments',
                  '${forecast.upcomingCommitments.toStringAsFixed(2)} ر.س',
                  Colors.orange.shade700,
                ),
              ),
              const Text(' = ', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              Expanded(
                child: _buildMetricCol(
                  isArabic ? 'المتاح للصرف' : 'Available',
                  '${available.toStringAsFixed(2)} ر.س',
                  AppColors.primaryDeepGreen,
                  isBold: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCol(String label, String value, Color color, {bool isBold = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey), textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(fontSize: 13, color: color, fontWeight: isBold ? FontWeight.bold : FontWeight.w600),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  // 4. Month-End Forecast
  Widget _buildForecastSection(FinancialForecastModel forecast, bool isDark, bool isArabic) {
    final confidenceLabel = isArabic ? forecast.confidenceLevelAr : forecast.confidenceLevelEn;

    return MizanCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  isArabic ? 'توقع الرصيد بنهاية الشهر' : 'Month-End Balance Forecast',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
              if (confidenceLabel.trim().isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primaryDeepGreen.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    confidenceLabel,
                    style: const TextStyle(fontSize: 10, color: AppColors.primaryDeepGreen, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _buildForecastBoundsItem(isArabic ? 'الحد الأدنى' : 'Low', forecast.monthEndBalance.low)),
              Expanded(child: _buildForecastBoundsItem(isArabic ? 'المتوقع' : 'Expected', forecast.monthEndBalance.expected, isPrimary: true)),
              Expanded(child: _buildForecastBoundsItem(isArabic ? 'الحد الأعلى' : 'High', forecast.monthEndBalance.high)),
            ],
          ),
          if ((isArabic ? forecast.explanationAr : forecast.explanationEn).trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              isArabic ? forecast.explanationAr : forecast.explanationEn,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildForecastBoundsItem(String label, double val, {bool isPrimary = false}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${val.toStringAsFixed(2)} ر.س',
          style: TextStyle(
            fontSize: isPrimary ? 18 : 14,
            fontWeight: FontWeight.bold,
            color: isPrimary ? AppColors.primaryDeepGreen : Colors.grey.shade700,
          ),
        ),
      ],
    );
  }

  // 5. Income vs Spending (strictly from server forecast payload; never hardcoded)
  Widget _buildIncomeVsSpendingSection(FinancialForecastModel forecast, bool isDark, bool isArabic) {
    final income = forecast.expectedRemainingIncome;
    final spending = forecast.expectedDiscretionarySpend;
    final hasBreakdown = income > 0 || spending > 0;
    final surplus = income - spending;
    final ratio = income > 0 ? (spending / income).clamp(0.0, 1.0) : 0.0;

    return MizanCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isArabic ? 'مقارنة الدخل بالمصروفات' : 'Income vs Spending',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 12),
          if (!hasBreakdown)
            Text(
              isArabic
                  ? 'بيانات مقارنة الدخل والمصروفات غير متاحة حالياً ضمن ملخص الخادم.'
                  : 'Income vs. spending breakdown is currently unavailable from the server.',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
              ),
            )
          else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    isArabic
                        ? 'الدخل المتوقع المتبقي: ${income.toStringAsFixed(2)} ر.س'
                        : 'Expected Remaining Income: ${income.toStringAsFixed(2)} SAR',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  isArabic
                      ? 'المصروف التقديري: ${spending.toStringAsFixed(2)} ر.س'
                      : 'Expected Spend: ${spending.toStringAsFixed(2)} SAR',
                  style: const TextStyle(fontSize: 12, color: Colors.red),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 8,
                backgroundColor: const Color(0xFFE8F2EC),
                color: AppColors.primaryDeepGreen,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isArabic
                  ? 'صافي الفرق المتوقع: ${surplus >= 0 ? "+" : ""}${surplus.toStringAsFixed(2)} ر.س'
                  : 'Expected Net Difference: ${surplus >= 0 ? "+" : ""}${surplus.toStringAsFixed(2)} SAR',
              style: TextStyle(
                fontSize: 11,
                color: surplus >= 0 ? AppColors.accentBrightGreen : AppColors.dangerRed,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // 6. Commitment Schedule Table
  Widget _buildCommitmentScheduleSection(CommitmentScheduleModel commitments, bool isDark, bool isArabic) {
    final currentGroup = commitments.months.isNotEmpty ? commitments.months.first : null;

    return MizanCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  isArabic ? 'جدول الالتزامات المجدولة' : 'Commitment Schedule',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${(currentGroup?.totalAmount ?? 0).toStringAsFixed(2)} ر.س',
                style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryDeepGreen),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (currentGroup != null && currentGroup.commitments.isNotEmpty)
            for (final item in currentGroup.commitments)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primaryDeepGreen.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.receipt_long, size: 16, color: AppColors.primaryDeepGreen),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isArabic ? item.nameAr : item.nameEn,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                          Text(
                            '${DateFormat('dd MMM').format(item.dueDate)} • ${item.frequency}',
                            style: const TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${item.amount.toStringAsFixed(2)} ر.س',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ],
                ),
              )
          else
            Text(isArabic ? 'لا توجد التزامات مسجلة' : 'No commitments recorded', style: const TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
    );
  }

  // 7. Timeline & Pressure
  Widget _buildTimelineSection(CommitmentScheduleModel commitments, bool isDark, bool isArabic) {
    final analysisText = isArabic ? commitments.aiAnalysisAr : commitments.aiAnalysisEn;

    return MizanCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isArabic ? 'الجدول الزمني للالتزامات' : 'Commitments Timeline',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
              const SizedBox(width: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [3, 6, 12].map((m) {
                  final isSel = _timelineSelectedMonths == m;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                      label: Text('$m${isArabic ? "ش" : "M"}', style: TextStyle(fontSize: 10, color: isSel ? Colors.white : null)),
                      selected: isSel,
                      selectedColor: AppColors.primaryDeepGreen,
                      onSelected: (_) => setState(() => _timelineSelectedMonths = m),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (commitments.months.isEmpty)
            Text(
              isArabic ? 'لا توجد بيانات جدول زمني متاحة حالياً.' : 'No timeline data is currently available.',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            )
          else
            SizedBox(
              height: 108,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: commitments.months.take(_timelineSelectedMonths).length,
                separatorBuilder: (context, index) => const SizedBox(width: 10),
                itemBuilder: (ctx, idx) {
                  final grp = commitments.months[idx];
                  final label = isArabic ? grp.monthLabelAr : grp.monthLabelEn;
                  return Container(
                    width: 96,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: grp.isHeavyMonth
                          ? Colors.red.withValues(alpha: 0.12)
                          : (isDark ? Colors.white10 : Colors.grey.shade100),
                      borderRadius: BorderRadius.circular(12),
                      border: grp.isHeavyMonth ? Border.all(color: Colors.red.shade400, width: 1.5) : null,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(label.split(' ').first, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(grp.totalAmount.toStringAsFixed(0), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: grp.isHeavyMonth ? Colors.red.shade700 : null)),
                        Text(isArabic ? 'ر.س' : 'SAR', style: const TextStyle(fontSize: 9, color: Colors.grey)),
                        if (grp.isHeavyMonth)
                          Text(isArabic ? 'ذروة التزام' : 'Peak', style: const TextStyle(fontSize: 9, color: Colors.red, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  );
                },
              ),
            ),
          if (analysisText.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFAF6EB),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, size: 16, color: Colors.orange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      analysisText,
                      style: const TextStyle(fontSize: 11, color: Colors.black87),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // 8. Safe Daily Spending & Server-backed Optimization
  Widget _buildBudgetOptimizationSection(double safeDaily, bool isDark, bool isArabic) {
    return MizanCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  isArabic ? 'سقف الصرف اليومي الآمن' : 'Safe Daily Spending Cap',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${safeDaily.toStringAsFixed(2)} ${isArabic ? "ر.س/يومي" : "SAR/day"}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.primaryDeepGreen),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isArabic
                ? 'الحفاظ على هذا السقف يضمن لك تغطية الالتزامات وبلوغ نهاية الشهر بأمان.'
                : 'Staying under this daily cap ensures covering commitments and finishing the month securely.',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primaryDeepGreen,
                side: const BorderSide(color: AppColors.primaryDeepGreen),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.tune, size: 18),
              label: Text(isArabic ? 'إعادة جدولة الميزانية (Optimize)' : 'Optimize My Budget'),
              onPressed: () => _showOptimizeDialog(context, isArabic),
            ),
          ),
        ],
      ),
    );
  }

  void _showOptimizeDialog(BuildContext context, bool isArabic) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isArabic ? 'إعادة جدولة الميزانية' : 'Optimize Budget'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isArabic
                  ? 'اختر الهدف التخطيطي لطلب إعادة احتساب توزيع السيولة من الخادم:'
                  : 'Select an objective to request a budget optimization from the server:',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            ListTile(
              dense: true,
              leading: const Icon(Icons.balance, color: AppColors.primaryDeepGreen),
              title: Text(isArabic ? 'متوازن' : 'Balanced'),
              onTap: () {
                Navigator.pop(ctx);
                _requestBudgetOptimization('Balanced', isArabic);
              },
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.savings, color: Colors.amber),
              title: Text(isArabic ? 'زيادة الادخار' : 'Save More'),
              onTap: () {
                Navigator.pop(ctx);
                _requestBudgetOptimization('SaveMore', isArabic);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _requestBudgetOptimization(String objective, bool isArabic) async {
    try {
      final plan = await ref.read(aiServiceProvider).optimizeBudget(objective);
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(isArabic ? plan.optimizedPlan.planNameAr : plan.optimizedPlan.planNameEn),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isArabic
                    ? 'سقف الصرف اليومي المقترح: ${plan.optimizedPlan.dailySpendTarget.toStringAsFixed(2)} ر.س'
                    : 'Suggested daily cap: ${plan.optimizedPlan.dailySpendTarget.toStringAsFixed(2)} SAR',
              ),
              const SizedBox(height: 4),
              Text(
                isArabic
                    ? 'الادخار الشهري المقترح: ${plan.optimizedPlan.savingsTarget.toStringAsFixed(2)} ر.س'
                    : 'Suggested monthly savings: ${plan.optimizedPlan.savingsTarget.toStringAsFixed(2)} SAR',
              ),
              const SizedBox(height: 8),
              Text(
                isArabic ? plan.explanationAr : plan.explanationEn,
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(isArabic ? 'إغلاق' : 'Close'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isArabic
                ? 'خدمة تحسين الميزانية غير متاحة حالياً من الخادم.'
                : 'Budget optimization is currently unavailable from the server.',
          ),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    }
  }

  // 9. Loan Scenario Analyzer
  Widget _buildLoanAnalyzerSection(LoanScenarioState state, bool isDark, bool isArabic) {
    return MizanCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isArabic ? 'محلل القروض والتمويل' : 'Loan Scenario Analyzer',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
              if (state.result != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: state.result!.commitmentRatioAfter > 0.40
                        ? Colors.orange.withValues(alpha: 0.2)
                        : AppColors.accentBrightGreen.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    isArabic ? state.result!.ratingAr : state.result!.ratingEn,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(isArabic ? 'مبلغ التمويل:' : 'Amount:', style: const TextStyle(fontSize: 12)),
              Text('${state.loanAmount.toStringAsFixed(0)} ر.س', style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          Slider(
            value: state.loanAmount,
            min: 10000,
            max: 200000,
            divisions: 19,
            activeColor: AppColors.primaryDeepGreen,
            onChanged: (v) {
              ref.read(loanScenarioProvider.notifier).calculate(amount: v);
            },
          ),
          if (state.isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(color: AppColors.primaryDeepGreen),
            )
          else if (state.result != null) ...[
            Row(
              children: [
                Expanded(child: _buildLoanStat(isArabic ? 'القسط المقدر' : 'Installment', '${state.result!.monthlyInstallment.toStringAsFixed(2)} ر.س')),
                Expanded(child: _buildLoanStat(isArabic ? 'نسبة الالتزامات' : 'DTI After', '${(state.result!.commitmentRatioAfter * 100).toStringAsFixed(1)}%')),
                Expanded(child: _buildLoanStat(isArabic ? 'المتبقي شهرياً' : 'Cash Margin', '${state.result!.monthlyAvailableCashAfter.toStringAsFixed(2)} ر.س')),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              isArabic ? state.result!.explanationAr : state.result!.explanationEn,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
              ),
            ),
          ] else
            Row(
              children: [
                Expanded(
                  child: Text(
                    isArabic
                        ? 'نتائج محاكاة القرض غير متاحة حالياً من الخادم.'
                        : 'Loan simulation results are currently unavailable from the server.',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => ref.read(loanScenarioProvider.notifier).calculate(),
                  child: Text(isArabic ? 'إعادة المحاولة' : 'Retry'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildLoanStat(String label, String value) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
          ),
        ),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.primaryDeepGreen)),
      ],
    );
  }

  // 10. What-If Lab
  Widget _buildWhatIfLabSection(WhatIfState state, bool isDark, bool isArabic) {
    return MizanCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isArabic ? 'مختبر "ماذا لو؟" التفاعلي' : 'What-If Scenario Lab',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _selectedWhatIfType,
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
            items: [
              DropdownMenuItem(value: 'MajorPurchase', child: Text(isArabic ? 'شراء سلعة كبرى' : 'Major Purchase')),
              DropdownMenuItem(value: 'SalaryRaise', child: Text(isArabic ? 'زيادة في الراتب' : 'Salary Raise')),
              DropdownMenuItem(value: 'ExpenseReduction', child: Text(isArabic ? 'خفض المصروفات 15%' : 'Expense Cut 15%')),
              DropdownMenuItem(value: 'ExtraCommitment', child: Text(isArabic ? 'إضافة التزام شهري' : 'New Monthly Commitment')),
            ],
            onChanged: (v) {
              if (v != null) {
                setState(() => _selectedWhatIfType = v);
                ref.read(whatIfProvider.notifier).simulate(type: v, amount: _whatIfAmount);
              }
            },
          ),
          const SizedBox(height: 10),
          if (state.isLoading)
            const LinearProgressIndicator(color: AppColors.primaryDeepGreen)
          else if (state.result != null)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark ? Colors.white10 : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          isArabic ? state.result!.titleAr : state.result!.titleEn,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isArabic ? state.result!.feasibilityRatingAr : state.result!.feasibilityRatingEn,
                        style: const TextStyle(color: AppColors.primaryDeepGreen, fontWeight: FontWeight.bold, fontSize: 11),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(isArabic ? state.result!.explanationAr : state.result!.explanationEn, style: const TextStyle(fontSize: 11)),
                ],
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: Text(
                    isArabic
                        ? 'نتائج محاكاة "ماذا لو؟" غير متاحة حالياً من الخادم.'
                        : 'What-If simulation results are currently unavailable from the server.',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => ref.read(whatIfProvider.notifier).simulate(
                        type: _selectedWhatIfType,
                        amount: _whatIfAmount,
                      ),
                  child: Text(isArabic ? 'إعادة المحاولة' : 'Retry'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  // 11. Disclaimer
  Widget _buildDisclaimerSection(bool isDark, bool isArabic) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.white10 : Colors.grey.shade200,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.gavel, size: 16, color: Colors.grey),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isArabic
                  ? 'إخلاء مسؤولية: ميزان يقدم دراسات وتحليلات تخطيط مالي تقديرية ولا يُعد جهة تمويل أو وساطة أو استشارة مالية مرخصة.'
                  : 'Disclaimer: Mizan provides financial planning estimates and is not a licensed lender or financial advisory institution.',
              style: const TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }
}
