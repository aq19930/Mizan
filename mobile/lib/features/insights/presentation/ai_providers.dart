import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../data/models/ai_models.dart';
import '../services/ai_service.dart';

final aiServiceProvider = Provider<MizanAiService>((ref) {
  final dio = ref.watch(dioProvider);
  return MizanAiService(dio: dio);
});

final analysisSummaryProvider = FutureProvider<AnalysisSummaryModel>((ref) async {
  final service = ref.watch(aiServiceProvider);
  return service.getAnalysisSummary();
});

// -----------------------------------------------------------------------------
// AI Chat State & Notifier
// -----------------------------------------------------------------------------
class AIChatState {
  final List<AIChatMessageModel> messages;
  final bool isLoading;
  final String? currentLoadingStep;
  final String? errorMessage;
  final String? conversationId;
  final List<AIConversationModel> conversations;
  final bool isLoadingConversations;
  final List<String> quickStarterQuestions;

  AIChatState({
    this.messages = const [],
    this.isLoading = false,
    this.currentLoadingStep,
    this.errorMessage,
    this.conversationId,
    this.conversations = const [],
    this.isLoadingConversations = false,
    this.quickStarterQuestions = const [
      'حلل وضعي المالي',
      'كم أقدر أصرف؟',
      'وش التزاماتي القادمة؟',
      'رتب لي الراتب',
      'هل أقدر آخذ قرض؟',
      'هل أقدر أشتري سيارة؟',
      'كيف أوفر أكثر؟',
      'توقع رصيدي نهاية الشهر',
    ],
  });

  AIChatState copyWith({
    List<AIChatMessageModel>? messages,
    bool? isLoading,
    String? currentLoadingStep,
    String? errorMessage,
    String? conversationId,
    bool clearConversationId = false,
    List<AIConversationModel>? conversations,
    bool? isLoadingConversations,
    List<String>? quickStarterQuestions,
  }) {
    return AIChatState(
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      currentLoadingStep: currentLoadingStep,
      errorMessage: errorMessage,
      conversationId:
          clearConversationId ? null : (conversationId ?? this.conversationId),
      conversations: conversations ?? this.conversations,
      isLoadingConversations:
          isLoadingConversations ?? this.isLoadingConversations,
      quickStarterQuestions:
          quickStarterQuestions ?? this.quickStarterQuestions,
    );
  }
}

class AIChatNotifier extends StateNotifier<AIChatState> {
  final MizanAiService _service;

  static final AIChatMessageModel _initialGreeting = AIChatMessageModel(
    id: 'welcome_1',
    role: 'assistant',
    content: 'مرحبًا 👋\n'
        'أنا مستشار ميزان المالي.\n\n'
        'أقدر أساعدك في فهم مصروفاتك، التزاماتك، ميزانيتك، والتخطيط للقرارات المالية بناءً على بياناتك المعتمدة في ميزان.\n\n'
        'وش حاب تعرف؟',
    cards: const [],
    calculationReferences: const [],
    createdAt: DateTime.now(),
  );

  AIChatNotifier(this._service) : super(AIChatState()) {
    state = state.copyWith(messages: [_initialGreeting]);
  }

  Future<void> loadConversations() async {
    state = state.copyWith(isLoadingConversations: true);
    List<AIConversationModel> convs = state.conversations;
    List<String> questions = state.quickStarterQuestions;

    try {
      convs = await _service.getConversations();
    } catch (_) {
      convs = const [];
    }

    try {
      final fetched = await _service.getSuggestedQuestions();
      if (fetched.isNotEmpty) {
        questions = fetched;
      }
    } catch (_) {
      // Retain static non-financial starter prompts when endpoint is unavailable.
    }

    if (!mounted) return;
    state = state.copyWith(
      conversations: convs,
      quickStarterQuestions: questions,
      isLoadingConversations: false,
      errorMessage: state.errorMessage,
    );
  }

  Future<void> startNewConversation({String? titleAr, String? titleEn}) async {
    try {
      final conv = await _service.createConversation(
        titleAr: titleAr,
        titleEn: titleEn,
      );
      if (!mounted) return;
      state = state.copyWith(
        conversationId: conv.id,
        messages: [_initialGreeting],
        errorMessage: null,
      );
      await loadConversations();
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(
        clearConversationId: true,
        messages: [_initialGreeting],
        errorMessage:
            'تعذر إنشاء محادثة جديدة حالياً. خدمة المستشار المالي غير متاحة.',
      );
    }
  }

  void selectConversation(AIConversationModel conversation) {
    state = state.copyWith(
      conversationId: conversation.id,
      messages: [_initialGreeting],
      errorMessage: null,
    );
  }

  Future<void> sendMessage(String text, {String language = 'ar'}) async {
    if (text.trim().isEmpty) return;

    final userMsg = AIChatMessageModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      role: 'user',
      content: text.trim(),
      createdAt: DateTime.now(),
    );

    String loadingStep = language == 'ar'
        ? 'جاري فحص ميزانيتك وبياناتك المالية...'
        : 'Checking your financial data...';
    final lower = text.toLowerCase();
    if (lower.contains('قرض') ||
        lower.contains('تمويل') ||
        lower.contains('loan')) {
      loadingStep = language == 'ar'
          ? 'جاري فحص سيناريو التمويل عبر الخادم...'
          : 'Evaluating loan scenario with the server...';
    } else if (lower.contains('اشتري') ||
        lower.contains('شراء') ||
        lower.contains('جوال') ||
        lower.contains('buy')) {
      loadingStep = language == 'ar'
          ? 'جاري اختبار جدوى الشراء عبر الخادم...'
          : 'Testing purchase feasibility with the server...';
    } else if (lower.contains('التزام') ||
        lower.contains('فواتير') ||
        lower.contains('قسط')) {
      loadingStep = language == 'ar'
          ? 'جاري مراجعة جدول الالتزامات عبر الخادم...'
          : 'Checking commitments schedule with the server...';
    }

    state = state.copyWith(
      messages: [...state.messages, userMsg],
      isLoading: true,
      currentLoadingStep: loadingStep,
      errorMessage: null,
    );

    try {
      final reply = await _service.sendChatMessage(
        text.trim(),
        conversationId: state.conversationId,
        language: language,
      );
      if (!mounted) return;
      state = state.copyWith(
        messages: [...state.messages, reply],
        isLoading: false,
        currentLoadingStep: null,
        errorMessage: null,
      );
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        currentLoadingStep: null,
        errorMessage: language == 'ar'
            ? 'المستشار المالي غير متاح حالياً. تعذر جلب رد مكتمل من الخادم.'
            : 'Financial advisor is currently unavailable. Could not load a complete response from the server.',
      );
    }
  }

  void reset() {
    state = state.copyWith(
      messages: [_initialGreeting],
      clearConversationId: true,
      errorMessage: null,
      currentLoadingStep: null,
    );
  }
}

final aiChatProvider =
    StateNotifierProvider<AIChatNotifier, AIChatState>((ref) {
  final service = ref.watch(aiServiceProvider);
  return AIChatNotifier(service);
});

// -----------------------------------------------------------------------------
// Loan Scenario State & Notifier
// -----------------------------------------------------------------------------
class LoanScenarioState {
  final double loanAmount;
  final double annualRate;
  final int durationMonths;
  final LoanScenarioResultModel? result;
  final bool isLoading;
  final String? errorMessage;

  LoanScenarioState({
    this.loanAmount = 50000.0,
    this.annualRate = 5.5,
    this.durationMonths = 36,
    this.result,
    this.isLoading = false,
    this.errorMessage,
  });

  LoanScenarioState copyWith({
    double? loanAmount,
    double? annualRate,
    int? durationMonths,
    LoanScenarioResultModel? result,
    bool clearResult = false,
    bool? isLoading,
    String? errorMessage,
  }) {
    return LoanScenarioState(
      loanAmount: loanAmount ?? this.loanAmount,
      annualRate: annualRate ?? this.annualRate,
      durationMonths: durationMonths ?? this.durationMonths,
      result: clearResult ? null : (result ?? this.result),
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
    );
  }
}

class LoanScenarioNotifier extends StateNotifier<LoanScenarioState> {
  final MizanAiService _service;

  LoanScenarioNotifier(this._service) : super(LoanScenarioState()) {
    calculate();
  }

  Future<void> calculate({double? amount, double? rate, int? duration}) async {
    final curAmount = amount ?? state.loanAmount;
    final curRate = rate ?? state.annualRate;
    final curDuration = duration ?? state.durationMonths;

    state = state.copyWith(
      loanAmount: curAmount,
      annualRate: curRate,
      durationMonths: curDuration,
      isLoading: true,
      errorMessage: null,
    );

    try {
      final res = await _service.calculateLoanScenario(
        loanAmount: curAmount,
        annualRate: curRate,
        durationMonths: curDuration,
      );
      if (!mounted) return;
      state = state.copyWith(
        result: res,
        isLoading: false,
        errorMessage: null,
      );
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(
        clearResult: true,
        isLoading: false,
        errorMessage: 'unavailable',
      );
    }
  }
}

final loanScenarioProvider =
    StateNotifierProvider<LoanScenarioNotifier, LoanScenarioState>((ref) {
  final service = ref.watch(aiServiceProvider);
  return LoanScenarioNotifier(service);
});

// -----------------------------------------------------------------------------
// What-If State & Notifier
// -----------------------------------------------------------------------------
class WhatIfState {
  final String scenarioType;
  final double amount;
  final WhatIfResultModel? result;
  final bool isLoading;
  final String? errorMessage;

  WhatIfState({
    this.scenarioType = 'MajorPurchase',
    this.amount = 4500.0,
    this.result,
    this.isLoading = false,
    this.errorMessage,
  });

  WhatIfState copyWith({
    String? scenarioType,
    double? amount,
    WhatIfResultModel? result,
    bool clearResult = false,
    bool? isLoading,
    String? errorMessage,
  }) {
    return WhatIfState(
      scenarioType: scenarioType ?? this.scenarioType,
      amount: amount ?? this.amount,
      result: clearResult ? null : (result ?? this.result),
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
    );
  }
}

class WhatIfNotifier extends StateNotifier<WhatIfState> {
  final MizanAiService _service;

  WhatIfNotifier(this._service) : super(WhatIfState()) {
    simulate();
  }

  Future<void> simulate({String? type, double? amount}) async {
    final curType = type ?? state.scenarioType;
    final curAmount = amount ?? state.amount;

    state = state.copyWith(
      scenarioType: curType,
      amount: curAmount,
      isLoading: true,
      errorMessage: null,
    );
    try {
      final res = await _service.simulateWhatIf(curType, curAmount);
      if (!mounted) return;
      state = state.copyWith(
        result: res,
        isLoading: false,
        errorMessage: null,
      );
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(
        clearResult: true,
        isLoading: false,
        errorMessage: 'unavailable',
      );
    }
  }
}

final whatIfProvider =
    StateNotifierProvider<WhatIfNotifier, WhatIfState>((ref) {
  final service = ref.watch(aiServiceProvider);
  return WhatIfNotifier(service);
});
