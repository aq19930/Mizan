double _requireDouble(Map<String, dynamic> json, String key) {
  final raw = json[key];
  if (raw is num && raw.isFinite) {
    return raw.toDouble();
  }
  throw FormatException('Missing or invalid numeric field: $key');
}

int _requireInt(Map<String, dynamic> json, String key) {
  final raw = json[key];
  if (raw is int) return raw;
  if (raw is num && raw.isFinite && raw == raw.truncateToDouble()) {
    return raw.toInt();
  }
  throw FormatException('Missing or invalid integer field: $key');
}

bool _requireBool(Map<String, dynamic> json, String key) {
  final raw = json[key];
  if (raw is bool) return raw;
  throw FormatException('Missing or invalid boolean field: $key');
}

String _requireString(Map<String, dynamic> json, String key) {
  final raw = json[key];
  if (raw is String && raw.trim().isNotEmpty) {
    return raw;
  }
  throw FormatException('Missing or invalid string field: $key');
}

String _optionalString(Map<String, dynamic> json, String key) {
  final raw = json[key];
  return raw is String ? raw : '';
}

Map<String, dynamic> _requireMap(Map<String, dynamic> json, String key) {
  final raw = json[key];
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) {
    return Map<String, dynamic>.from(raw);
  }
  throw FormatException('Missing or invalid object field: $key');
}

DateTime _requireDateTime(Map<String, dynamic> json, String key) {
  final raw = json[key];
  if (raw is String) {
    final parsed = DateTime.tryParse(raw);
    if (parsed != null) return parsed;
  }
  throw FormatException('Missing or invalid date field: $key');
}

class HealthFactorModel {
  final String nameAr;
  final String nameEn;
  final double weight;
  final double score;
  final String statusAr;
  final String statusEn;
  final String descriptionAr;
  final String descriptionEn;

  HealthFactorModel({
    required this.nameAr,
    required this.nameEn,
    required this.weight,
    required this.score,
    required this.statusAr,
    required this.statusEn,
    required this.descriptionAr,
    required this.descriptionEn,
  });

  factory HealthFactorModel.fromJson(Map<String, dynamic> json) {
    return HealthFactorModel(
      nameAr: _optionalString(json, 'nameAr'),
      nameEn: _optionalString(json, 'nameEn'),
      weight: _requireDouble(json, 'weight'),
      score: _requireDouble(json, 'score'),
      statusAr: _optionalString(json, 'statusAr'),
      statusEn: _optionalString(json, 'statusEn'),
      descriptionAr: _optionalString(json, 'descriptionAr'),
      descriptionEn: _optionalString(json, 'descriptionEn'),
    );
  }
}

class FinancialHealthModel {
  final int score;
  final String statusAr;
  final String statusEn;
  final String summaryAr;
  final String summaryEn;
  final List<HealthFactorModel> factors;
  final String scoringFormula;
  final DateTime evaluatedAt;

  FinancialHealthModel({
    required this.score,
    required this.statusAr,
    required this.statusEn,
    required this.summaryAr,
    required this.summaryEn,
    required this.factors,
    required this.scoringFormula,
    required this.evaluatedAt,
  });

  factory FinancialHealthModel.fromJson(Map<String, dynamic> json) {
    final rawFactors = json['factors'];
    final factors = rawFactors is List
        ? rawFactors
            .map(
              (e) => HealthFactorModel.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList()
        : <HealthFactorModel>[];

    return FinancialHealthModel(
      score: _requireInt(json, 'score'),
      statusAr: _requireString(json, 'statusAr'),
      statusEn: _requireString(json, 'statusEn'),
      summaryAr: _optionalString(json, 'summaryAr'),
      summaryEn: _optionalString(json, 'summaryEn'),
      factors: factors,
      scoringFormula: _optionalString(json, 'scoringFormula'),
      evaluatedAt: _requireDateTime(json, 'evaluatedAt'),
    );
  }
}

class ForecastBoundsModel {
  final double low;
  final double expected;
  final double high;

  ForecastBoundsModel({
    required this.low,
    required this.expected,
    required this.high,
  });

  factory ForecastBoundsModel.fromJson(Map<String, dynamic> json) {
    return ForecastBoundsModel(
      low: _requireDouble(json, 'low'),
      expected: _requireDouble(json, 'expected'),
      high: _requireDouble(json, 'high'),
    );
  }
}

class FinancialForecastModel {
  final ForecastBoundsModel monthEndBalance;
  final double confidence;
  final String confidenceLevelAr;
  final String confidenceLevelEn;
  final String explanationAr;
  final String explanationEn;
  final double currentBalance;
  final double expectedRemainingIncome;
  final double expectedDiscretionarySpend;
  final double upcomingCommitments;
  final int daysRemainingInMonth;

  FinancialForecastModel({
    required this.monthEndBalance,
    required this.confidence,
    required this.confidenceLevelAr,
    required this.confidenceLevelEn,
    required this.explanationAr,
    required this.explanationEn,
    required this.currentBalance,
    required this.expectedRemainingIncome,
    required this.expectedDiscretionarySpend,
    required this.upcomingCommitments,
    required this.daysRemainingInMonth,
  });

  factory FinancialForecastModel.fromJson(Map<String, dynamic> json) {
    return FinancialForecastModel(
      monthEndBalance: ForecastBoundsModel.fromJson(
        _requireMap(json, 'monthEndBalance'),
      ),
      confidence: _requireDouble(json, 'confidence'),
      confidenceLevelAr: _optionalString(json, 'confidenceLevelAr'),
      confidenceLevelEn: _optionalString(json, 'confidenceLevelEn'),
      explanationAr: _optionalString(json, 'explanationAr'),
      explanationEn: _optionalString(json, 'explanationEn'),
      currentBalance: _requireDouble(json, 'currentBalance'),
      expectedRemainingIncome: _requireDouble(json, 'expectedRemainingIncome'),
      expectedDiscretionarySpend:
          _requireDouble(json, 'expectedDiscretionarySpend'),
      upcomingCommitments: _requireDouble(json, 'upcomingCommitments'),
      daysRemainingInMonth: _requireInt(json, 'daysRemainingInMonth'),
    );
  }
}

class ScheduledCommitmentItemModel {
  final String commitmentId;
  final String nameAr;
  final String nameEn;
  final String category;
  final double amount;
  final DateTime dueDate;
  final String frequency;
  final String status;
  final int remainingPayments;

  ScheduledCommitmentItemModel({
    required this.commitmentId,
    required this.nameAr,
    required this.nameEn,
    required this.category,
    required this.amount,
    required this.dueDate,
    required this.frequency,
    required this.status,
    required this.remainingPayments,
  });

  factory ScheduledCommitmentItemModel.fromJson(Map<String, dynamic> json) {
    return ScheduledCommitmentItemModel(
      commitmentId: json['commitmentId']?.toString() ?? '',
      nameAr: _optionalString(json, 'nameAr'),
      nameEn: _optionalString(json, 'nameEn'),
      category: _optionalString(json, 'category'),
      amount: _requireDouble(json, 'amount'),
      dueDate: _requireDateTime(json, 'dueDate'),
      frequency: _optionalString(json, 'frequency'),
      status: _optionalString(json, 'status'),
      remainingPayments: (json['remainingPayments'] is num)
          ? (json['remainingPayments'] as num).toInt()
          : 0,
    );
  }
}

class MonthlyCommitmentGroupModel {
  final String monthKey;
  final String monthLabelAr;
  final String monthLabelEn;
  final double totalAmount;
  final bool isHeavyMonth;
  final List<ScheduledCommitmentItemModel> commitments;

  MonthlyCommitmentGroupModel({
    required this.monthKey,
    required this.monthLabelAr,
    required this.monthLabelEn,
    required this.totalAmount,
    required this.isHeavyMonth,
    required this.commitments,
  });

  factory MonthlyCommitmentGroupModel.fromJson(Map<String, dynamic> json) {
    final rawCommitments = json['commitments'];
    return MonthlyCommitmentGroupModel(
      monthKey: _optionalString(json, 'monthKey'),
      monthLabelAr: _optionalString(json, 'monthLabelAr'),
      monthLabelEn: _optionalString(json, 'monthLabelEn'),
      totalAmount: _requireDouble(json, 'totalAmount'),
      isHeavyMonth: json['isHeavyMonth'] == true,
      commitments: rawCommitments is List
          ? rawCommitments
              .map(
                (e) => ScheduledCommitmentItemModel.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList()
          : <ScheduledCommitmentItemModel>[],
    );
  }
}

class CommitmentScheduleModel {
  final int totalMonths;
  final double totalObligations;
  final double monthlyAverage;
  final List<String> heavyMonths;
  final List<MonthlyCommitmentGroupModel> months;
  final String aiAnalysisAr;
  final String aiAnalysisEn;

  CommitmentScheduleModel({
    required this.totalMonths,
    required this.totalObligations,
    required this.monthlyAverage,
    required this.heavyMonths,
    required this.months,
    required this.aiAnalysisAr,
    required this.aiAnalysisEn,
  });

  factory CommitmentScheduleModel.fromJson(Map<String, dynamic> json) {
    final rawMonths = json['months'];
    return CommitmentScheduleModel(
      totalMonths: _requireInt(json, 'totalMonths'),
      totalObligations: _requireDouble(json, 'totalObligations'),
      monthlyAverage: _requireDouble(json, 'monthlyAverage'),
      heavyMonths: (json['heavyMonths'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      months: rawMonths is List
          ? rawMonths
              .map(
                (e) => MonthlyCommitmentGroupModel.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList()
          : <MonthlyCommitmentGroupModel>[],
      aiAnalysisAr: _optionalString(json, 'aiAnalysisAr'),
      aiAnalysisEn: _optionalString(json, 'aiAnalysisEn'),
    );
  }
}

class AnalysisSummaryModel {
  final FinancialHealthModel health;
  final FinancialForecastModel forecast;
  final CommitmentScheduleModel commitments;
  final String aiAnalysisTextAr;
  final String aiAnalysisTextEn;
  final double safeDailySpending;
  final DateTime lastUpdated;

  AnalysisSummaryModel({
    required this.health,
    required this.forecast,
    required this.commitments,
    required this.aiAnalysisTextAr,
    required this.aiAnalysisTextEn,
    required this.safeDailySpending,
    required this.lastUpdated,
  });

  factory AnalysisSummaryModel.fromJson(Map<String, dynamic> json) {
    return AnalysisSummaryModel(
      health: FinancialHealthModel.fromJson(_requireMap(json, 'health')),
      forecast: FinancialForecastModel.fromJson(_requireMap(json, 'forecast')),
      commitments: CommitmentScheduleModel.fromJson(
        _requireMap(json, 'commitments'),
      ),
      aiAnalysisTextAr: _optionalString(json, 'aiAnalysisTextAr'),
      aiAnalysisTextEn: _optionalString(json, 'aiAnalysisTextEn'),
      safeDailySpending: _requireDouble(json, 'safeDailySpending'),
      lastUpdated: _requireDateTime(json, 'lastUpdated'),
    );
  }
}

class StressTestResultModel {
  final String scenarioKey;
  final String titleAr;
  final String titleEn;
  final double monthlyCommitments;
  final double disposableCash;
  final bool balanceStaysPositive;
  final bool emergencyReserveRequired;
  final String riskRatingAr;
  final String riskRatingEn;

  StressTestResultModel({
    required this.scenarioKey,
    required this.titleAr,
    required this.titleEn,
    required this.monthlyCommitments,
    required this.disposableCash,
    required this.balanceStaysPositive,
    required this.emergencyReserveRequired,
    required this.riskRatingAr,
    required this.riskRatingEn,
  });

  factory StressTestResultModel.fromJson(Map<String, dynamic> json) {
    return StressTestResultModel(
      scenarioKey: _optionalString(json, 'scenarioKey'),
      titleAr: _optionalString(json, 'titleAr'),
      titleEn: _optionalString(json, 'titleEn'),
      monthlyCommitments: _requireDouble(json, 'monthlyCommitments'),
      disposableCash: _requireDouble(json, 'disposableCash'),
      balanceStaysPositive: _requireBool(json, 'balanceStaysPositive'),
      emergencyReserveRequired: json['emergencyReserveRequired'] == true,
      riskRatingAr: _optionalString(json, 'riskRatingAr'),
      riskRatingEn: _optionalString(json, 'riskRatingEn'),
    );
  }
}

class LoanScenarioResultModel {
  final double loanAmount;
  final double annualRate;
  final int durationMonths;
  final double monthlyInstallment;
  final double totalPayments;
  final double totalFinancingCost;
  final DateTime expectedEndDate;
  final double existingMonthlyCommitments;
  final double newTotalCommitments;
  final double commitmentRatioBefore;
  final double commitmentRatioAfter;
  final double monthlyAvailableCashBefore;
  final double monthlyAvailableCashAfter;
  final String ratingAr;
  final String ratingEn;
  final String explanationAr;
  final String explanationEn;
  final List<StressTestResultModel> stressTests;
  final String disclaimerAr;
  final String disclaimerEn;

  LoanScenarioResultModel({
    required this.loanAmount,
    required this.annualRate,
    required this.durationMonths,
    required this.monthlyInstallment,
    required this.totalPayments,
    required this.totalFinancingCost,
    required this.expectedEndDate,
    required this.existingMonthlyCommitments,
    required this.newTotalCommitments,
    required this.commitmentRatioBefore,
    required this.commitmentRatioAfter,
    required this.monthlyAvailableCashBefore,
    required this.monthlyAvailableCashAfter,
    required this.ratingAr,
    required this.ratingEn,
    required this.explanationAr,
    required this.explanationEn,
    required this.stressTests,
    required this.disclaimerAr,
    required this.disclaimerEn,
  });

  factory LoanScenarioResultModel.fromJson(Map<String, dynamic> json) {
    final rawStress = json['stressTests'];
    return LoanScenarioResultModel(
      loanAmount: _requireDouble(json, 'loanAmount'),
      annualRate: _requireDouble(json, 'annualRate'),
      durationMonths: _requireInt(json, 'durationMonths'),
      monthlyInstallment: _requireDouble(json, 'monthlyInstallment'),
      totalPayments: _requireDouble(json, 'totalPayments'),
      totalFinancingCost: _requireDouble(json, 'totalFinancingCost'),
      expectedEndDate: _requireDateTime(json, 'expectedEndDate'),
      existingMonthlyCommitments:
          _requireDouble(json, 'existingMonthlyCommitments'),
      newTotalCommitments: _requireDouble(json, 'newTotalCommitments'),
      commitmentRatioBefore: _requireDouble(json, 'commitmentRatioBefore'),
      commitmentRatioAfter: _requireDouble(json, 'commitmentRatioAfter'),
      monthlyAvailableCashBefore:
          _requireDouble(json, 'monthlyAvailableCashBefore'),
      monthlyAvailableCashAfter:
          _requireDouble(json, 'monthlyAvailableCashAfter'),
      ratingAr: _requireString(json, 'ratingAr'),
      ratingEn: _requireString(json, 'ratingEn'),
      explanationAr: _optionalString(json, 'explanationAr'),
      explanationEn: _optionalString(json, 'explanationEn'),
      stressTests: rawStress is List
          ? rawStress
              .map(
                (e) => StressTestResultModel.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList()
          : <StressTestResultModel>[],
      disclaimerAr: _optionalString(json, 'disclaimerAr'),
      disclaimerEn: _optionalString(json, 'disclaimerEn'),
    );
  }
}

class LoanCompareResultModel {
  final List<LoanScenarioResultModel> results;
  final int recommendedOptionIndex;
  final String comparisonAnalysisAr;
  final String comparisonAnalysisEn;

  LoanCompareResultModel({
    required this.results,
    required this.recommendedOptionIndex,
    required this.comparisonAnalysisAr,
    required this.comparisonAnalysisEn,
  });

  factory LoanCompareResultModel.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];
    if (rawResults is! List) {
      throw const FormatException('Missing or invalid list field: results');
    }
    return LoanCompareResultModel(
      results: rawResults
          .map(
            (e) => LoanScenarioResultModel.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(),
      recommendedOptionIndex: _requireInt(json, 'recommendedOptionIndex'),
      comparisonAnalysisAr: _optionalString(json, 'comparisonAnalysisAr'),
      comparisonAnalysisEn: _optionalString(json, 'comparisonAnalysisEn'),
    );
  }
}

class BudgetPlanComparisonModel {
  final String planNameAr;
  final String planNameEn;
  final double dailySpendTarget;
  final double savingsTarget;
  final double emergencyReserve;
  final double reservedForCommitments;
  final double discretionaryPool;
  final String rationaleAr;
  final String rationaleEn;

  BudgetPlanComparisonModel({
    required this.planNameAr,
    required this.planNameEn,
    required this.dailySpendTarget,
    required this.savingsTarget,
    required this.emergencyReserve,
    required this.reservedForCommitments,
    required this.discretionaryPool,
    required this.rationaleAr,
    required this.rationaleEn,
  });

  factory BudgetPlanComparisonModel.fromJson(Map<String, dynamic> json) {
    return BudgetPlanComparisonModel(
      planNameAr: _optionalString(json, 'planNameAr'),
      planNameEn: _optionalString(json, 'planNameEn'),
      dailySpendTarget: _requireDouble(json, 'dailySpendTarget'),
      savingsTarget: _requireDouble(json, 'savingsTarget'),
      emergencyReserve: _requireDouble(json, 'emergencyReserve'),
      reservedForCommitments: _requireDouble(json, 'reservedForCommitments'),
      discretionaryPool: _requireDouble(json, 'discretionaryPool'),
      rationaleAr: _optionalString(json, 'rationaleAr'),
      rationaleEn: _optionalString(json, 'rationaleEn'),
    );
  }
}

class BudgetOptimizationModel {
  final BudgetPlanComparisonModel currentPlan;
  final BudgetPlanComparisonModel optimizedPlan;
  final String explanationAr;
  final String explanationEn;
  final List<String> actionStepsAr;
  final List<String> actionStepsEn;

  BudgetOptimizationModel({
    required this.currentPlan,
    required this.optimizedPlan,
    required this.explanationAr,
    required this.explanationEn,
    required this.actionStepsAr,
    required this.actionStepsEn,
  });

  factory BudgetOptimizationModel.fromJson(Map<String, dynamic> json) {
    return BudgetOptimizationModel(
      currentPlan: BudgetPlanComparisonModel.fromJson(
        _requireMap(json, 'currentPlan'),
      ),
      optimizedPlan: BudgetPlanComparisonModel.fromJson(
        _requireMap(json, 'optimizedPlan'),
      ),
      explanationAr: _optionalString(json, 'explanationAr'),
      explanationEn: _optionalString(json, 'explanationEn'),
      actionStepsAr: (json['actionStepsAr'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      actionStepsEn: (json['actionStepsEn'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}

class WhatIfResultModel {
  final String scenarioType;
  final String titleAr;
  final String titleEn;
  final double immediateImpact;
  final double newMonthlyCommitments;
  final double newDisposableCash;
  final double newCommitmentRatio;
  final String feasibilityRatingAr;
  final String feasibilityRatingEn;
  final String explanationAr;
  final String explanationEn;

  WhatIfResultModel({
    required this.scenarioType,
    required this.titleAr,
    required this.titleEn,
    required this.immediateImpact,
    required this.newMonthlyCommitments,
    required this.newDisposableCash,
    required this.newCommitmentRatio,
    required this.feasibilityRatingAr,
    required this.feasibilityRatingEn,
    required this.explanationAr,
    required this.explanationEn,
  });

  factory WhatIfResultModel.fromJson(Map<String, dynamic> json) {
    return WhatIfResultModel(
      scenarioType: _requireString(json, 'scenarioType'),
      titleAr: _optionalString(json, 'titleAr'),
      titleEn: _optionalString(json, 'titleEn'),
      immediateImpact: _requireDouble(json, 'immediateImpact'),
      newMonthlyCommitments: _requireDouble(json, 'newMonthlyCommitments'),
      newDisposableCash: _requireDouble(json, 'newDisposableCash'),
      newCommitmentRatio: _requireDouble(json, 'newCommitmentRatio'),
      feasibilityRatingAr: _optionalString(json, 'feasibilityRatingAr'),
      feasibilityRatingEn: _optionalString(json, 'feasibilityRatingEn'),
      explanationAr: _optionalString(json, 'explanationAr'),
      explanationEn: _optionalString(json, 'explanationEn'),
    );
  }
}

class StructuredAICardModel {
  final String cardType;
  final String titleAr;
  final String titleEn;
  final Map<String, dynamic> data;
  final String? actionLabelAr;
  final String? actionLabelEn;
  final String? actionPayload;

  StructuredAICardModel({
    required this.cardType,
    required this.titleAr,
    required this.titleEn,
    required this.data,
    this.actionLabelAr,
    this.actionLabelEn,
    this.actionPayload,
  });

  factory StructuredAICardModel.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final dataMap = rawData is Map<String, dynamic>
        ? rawData
        : rawData is Map
            ? Map<String, dynamic>.from(rawData)
            : <String, dynamic>{};
    return StructuredAICardModel(
      cardType: _requireString(json, 'cardType'),
      titleAr: _optionalString(json, 'titleAr'),
      titleEn: _optionalString(json, 'titleEn'),
      data: dataMap,
      actionLabelAr: json['actionLabelAr']?.toString(),
      actionLabelEn: json['actionLabelEn']?.toString(),
      actionPayload: json['actionPayload']?.toString(),
    );
  }
}

class AISuggestedActionModel {
  final String actionId;
  final String labelAr;
  final String labelEn;
  final String actionType;
  final Map<String, dynamic> parameters;

  AISuggestedActionModel({
    required this.actionId,
    required this.labelAr,
    required this.labelEn,
    required this.actionType,
    required this.parameters,
  });

  factory AISuggestedActionModel.fromJson(Map<String, dynamic> json) {
    final rawParams = json['parameters'];
    return AISuggestedActionModel(
      actionId: _optionalString(json, 'actionId'),
      labelAr: _optionalString(json, 'labelAr'),
      labelEn: _optionalString(json, 'labelEn'),
      actionType: _optionalString(json, 'actionType'),
      parameters: rawParams is Map
          ? Map<String, dynamic>.from(rawParams)
          : const {},
    );
  }
}

class AIChatMessageModel {
  final String id;
  final String role; // 'user' or 'assistant'
  final String content;
  final String severity;
  final List<StructuredAICardModel> cards;
  final List<AISuggestedActionModel> suggestedActions;
  final List<String> calculationReferences;
  final List<String> suggestedQuestions;
  final DateTime createdAt;

  AIChatMessageModel({
    required this.id,
    required this.role,
    required this.content,
    this.severity = 'normal',
    this.cards = const [],
    this.suggestedActions = const [],
    this.calculationReferences = const [],
    this.suggestedQuestions = const [],
    required this.createdAt,
  });

  factory AIChatMessageModel.fromJson(Map<String, dynamic> json) {
    final rawContent = json['answer'] ?? json['content'];
    if (rawContent is! String || rawContent.trim().isEmpty) {
      throw const FormatException('Missing or empty chat message content');
    }

    return AIChatMessageModel(
      id: json['messageId']?.toString() ??
          json['id']?.toString() ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      role: _optionalString(json, 'role').isEmpty
          ? 'assistant'
          : _optionalString(json, 'role'),
      content: rawContent,
      severity: _optionalString(json, 'severity').isEmpty
          ? 'normal'
          : _optionalString(json, 'severity'),
      cards: (json['cards'] as List?)
              ?.map(
                (e) => StructuredAICardModel.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList() ??
          const [],
      suggestedActions: (json['suggestedActions'] as List?)
              ?.map(
                (e) => AISuggestedActionModel.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList() ??
          const [],
      calculationReferences: (json['calculationReferences'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      suggestedQuestions: (json['suggestedQuestions'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
              DateTime.now(),
    );
  }
}

class AIConversationModel {
  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int messageCount;

  AIConversationModel({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    required this.messageCount,
  });

  factory AIConversationModel.fromJson(Map<String, dynamic> json) {
    return AIConversationModel(
      id: _requireString(json, 'id'),
      title: _optionalString(json, 'title').isEmpty
          ? 'محادثة جديدة'
          : _optionalString(json, 'title'),
      createdAt: _requireDateTime(json, 'createdAt'),
      updatedAt: _requireDateTime(json, 'updatedAt'),
      messageCount: (json['messageCount'] as num?)?.toInt() ?? 0,
    );
  }
}
