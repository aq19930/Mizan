import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/notifications/notification_provider.dart';
import '../../../core/routing/app_router.dart';
import '../../budgets/presentation/budget_provider.dart';
import '../../commitments/presentation/commitments_provider.dart';
import '../../home/presentation/dashboard_provider.dart';
import '../../insights/presentation/ai_providers.dart';
import '../../transactions/presentation/transactions_provider.dart';
import '../data/auth_repository.dart';
import '../data/models/user_model.dart';

class AuthState {
  final UserModel? user;
  final bool isLoading;
  final String? error;
  final bool isAuthenticated;

  const AuthState({
    this.user,
    this.isLoading = false,
    this.error,
    this.isAuthenticated = false,
  });

  AuthState copyWith({
    UserModel? user,
    bool? isLoading,
    String? error,
    bool? isAuthenticated,
  }) {
    return AuthState(
      user: user ?? this.user,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  final AuthRepository _repo;
  final Ref _ref;

  AuthNotifier(this._repo, this._ref) : super(const AuthState());

  void _isolateUserScopedCaches() {
    resetPendingReviewNavigation();
    final providersToReset = <ProviderOrFamily>[
      dashboardProvider,
      walletsProvider,
      transactionsProvider,
      budgetsProvider,
      commitmentsProvider,
      analysisSummaryProvider,
      aiChatProvider,
      loanScenarioProvider,
      whatIfProvider,
      notificationSettingsProvider,
    ];
    for (final provider in providersToReset) {
      if (provider is ProviderBase && _ref.exists(provider)) {
        _ref.invalidate(provider);
      }
    }
  }

  Future<bool> restore() async {
    try {
      final previousUserId = state.user?.id;
      final user = await _repo.restore();
      if (user == null) return false;
      if (previousUserId != null && previousUserId != user.id) {
        _isolateUserScopedCaches();
      }
      state = AuthState(user: user, isAuthenticated: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> login(String email, String password) async {
    final previousUserId = state.user?.id;
    state = state.copyWith(isLoading: true, error: null);
    try {
      final user = await _repo.login(email: email, password: password);
      if (previousUserId != user.id) {
        _isolateUserScopedCaches();
      }
      state = state.copyWith(user: user, isAuthenticated: true, isLoading: false);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<bool> register({
    required String fullName,
    required String email,
    required String password,
    String preferredLanguage = 'ar',
  }) async {
    final previousUserId = state.user?.id;
    state = state.copyWith(isLoading: true, error: null);
    try {
      final user = await _repo.register(
        fullName: fullName,
        email: email,
        password: password,
        preferredLanguage: preferredLanguage,
      );
      if (previousUserId != user.id) {
        _isolateUserScopedCaches();
      }
      state = state.copyWith(user: user, isAuthenticated: true, isLoading: false);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<void> logout() async {
    await _repo.logout();
    state = const AuthState();
    _isolateUserScopedCaches();
  }
}

final authStateProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref.watch(authRepositoryProvider), ref);
});
