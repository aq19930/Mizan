import 'package:dio/dio.dart';
import '../../../core/config/api_config.dart';
import '../data/models/ai_models.dart';

class MizanAiService {
  final Dio _dio;

  MizanAiService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: ApiConfig.baseUrl,
                connectTimeout: ApiConfig.connectTimeout,
                receiveTimeout: ApiConfig.receiveTimeout,
              ),
            );

  Map<String, dynamic> _requireJsonObject(Response<dynamic> response, String endpoint) {
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw FormatException('Unexpected status $status from $endpoint');
    }
    final data = response.data;
    if (data is Map<String, dynamic>) {
      return data;
    }
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    throw FormatException('Incomplete or invalid JSON object from $endpoint');
  }

  List<dynamic> _requireJsonList(Response<dynamic> response, String endpoint) {
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw FormatException('Unexpected status $status from $endpoint');
    }
    final data = response.data;
    if (data is List) {
      return data;
    }
    throw FormatException('Incomplete or invalid JSON list from $endpoint');
  }

  Future<AnalysisSummaryModel> getAnalysisSummary() async {
    final response = await _dio.get('/analysis/summary');
    return AnalysisSummaryModel.fromJson(
      _requireJsonObject(response, '/analysis/summary'),
    );
  }

  Future<FinancialHealthModel> getFinancialHealth() async {
    final response = await _dio.get('/analysis/financial-health');
    return FinancialHealthModel.fromJson(
      _requireJsonObject(response, '/analysis/financial-health'),
    );
  }

  Future<FinancialForecastModel> getForecast() async {
    final response = await _dio.get('/analysis/forecast');
    return FinancialForecastModel.fromJson(
      _requireJsonObject(response, '/analysis/forecast'),
    );
  }

  Future<CommitmentScheduleModel> getCommitmentSchedule({int months = 12}) async {
    final response = await _dio.get(
      '/analysis/commitments',
      queryParameters: {'months': months},
    );
    return CommitmentScheduleModel.fromJson(
      _requireJsonObject(response, '/analysis/commitments'),
    );
  }

  Future<BudgetOptimizationModel> optimizeBudget(String objective) async {
    final response = await _dio.post(
      '/analysis/optimize-budget',
      data: {'objective': objective},
    );
    return BudgetOptimizationModel.fromJson(
      _requireJsonObject(response, '/analysis/optimize-budget'),
    );
  }

  Future<LoanScenarioResultModel> calculateLoanScenario({
    required double loanAmount,
    double annualRate = 5.5,
    int durationMonths = 36,
  }) async {
    final response = await _dio.post(
      '/scenarios/loan',
      data: {
        'loanAmount': loanAmount,
        'annualRate': annualRate,
        'durationMonths': durationMonths,
        'stressTest': true,
      },
    );
    return LoanScenarioResultModel.fromJson(
      _requireJsonObject(response, '/scenarios/loan'),
    );
  }

  Future<WhatIfResultModel> simulateWhatIf(
    String scenarioType,
    double amount,
  ) async {
    final response = await _dio.post(
      '/scenarios/what-if',
      data: {
        'scenarioType': scenarioType,
        'amount': amount,
      },
    );
    return WhatIfResultModel.fromJson(
      _requireJsonObject(response, '/scenarios/what-if'),
    );
  }

  Future<List<AIConversationModel>> getConversations() async {
    final response = await _dio.get('/ai/conversations');
    final list = _requireJsonList(response, '/ai/conversations');
    return list
        .map(
          (e) => AIConversationModel.fromJson(
            Map<String, dynamic>.from(e as Map),
          ),
        )
        .toList();
  }

  Future<AIConversationModel> createConversation({
    String? titleAr,
    String? titleEn,
  }) async {
    final response = await _dio.post(
      '/ai/conversations',
      data: {
        'titleAr': titleAr ?? 'محادثة مالية جديدة',
        'titleEn': titleEn ?? 'New Financial Consultation',
      },
    );
    return AIConversationModel.fromJson(
      _requireJsonObject(response, '/ai/conversations'),
    );
  }

  Future<List<String>> getSuggestedQuestions() async {
    final response = await _dio.get('/ai/suggested-questions');
    final map = _requireJsonObject(response, '/ai/suggested-questions');
    final questions = map['questions'];
    if (questions is! List) {
      throw const FormatException(
        'Missing questions list from /ai/suggested-questions',
      );
    }
    return questions.map((e) => e.toString()).toList();
  }

  Future<AIChatMessageModel> sendChatMessage(
    String message, {
    String? conversationId,
    String language = 'ar',
  }) async {
    final response = await _dio.post(
      '/ai/chat',
      data: {
        'message': message,
        'conversationId': conversationId,
        'language': language,
      },
    );
    return AIChatMessageModel.fromJson(
      _requireJsonObject(response, '/ai/chat'),
    );
  }
}
