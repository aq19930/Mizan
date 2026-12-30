import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/date/riyadh_date.dart';
import '../../../core/network/dio_client.dart';
import '../data/models/commitment_model.dart';

class CommitmentsNotifier
    extends StateNotifier<AsyncValue<List<CommitmentModel>>> {
  final Ref _ref;

  CommitmentsNotifier(this._ref) : super(const AsyncValue.loading()) {
    loadCommitments();
  }

  Future<void> loadCommitments() async {
    try {
      final dio = _ref.read(dioProvider);
      final response = await dio.get('/commitments');
      final list = (response.data as List<dynamic>)
          .map((e) => CommitmentModel.fromJson(e as Map<String, dynamic>))
          .toList();
      if (mounted) state = AsyncValue.data(list);
    } catch (e, stack) {
      if (mounted) state = AsyncValue.error(e, stack);
    }
  }

  Future<bool> addCommitment({
    required String title,
    String? description,
    required String category,
    required double amount,
    String currency = 'SAR',
    required String frequency,
    required DateTime dueDate,
    DateTime? startDate,
    String priority = 'Medium',
    String? merchant,
    String? notes,
  }) async {
    final effectiveStart = startDate ?? RiyadhDate.todayInRiyadh();
    await _ref
        .read(dioProvider)
        .post(
          '/commitments',
          data: {
            'title': title,
            'description': description ?? notes,
            'category': category,
            'amount': amount,
            'currency': currency,
            'frequency': frequency,
            'startDate': RiyadhDate.formatCalendarDayIsoUtc(effectiveStart),
            'dueDate': RiyadhDate.formatCalendarDayIsoUtc(dueDate),
            'priority': priority,
            'merchant': merchant,
          },
        );
    await loadCommitments();
    return true;
  }

  Future<void> markPaid(
    String commitmentId, {
    String? occurrenceId,
    double? actualAmount,
  }) async {
    final dio = _ref.read(dioProvider);
    await dio.post(
      '/commitments/$commitmentId/mark-paid',
      data: {'occurrenceId': occurrenceId, 'actualAmount': actualAmount},
    );
    await loadCommitments();
  }

  Future<void> deleteCommitment(String id) async {
    await _ref.read(dioProvider).delete('/commitments/$id');
    await loadCommitments();
  }
}

final commitmentsProvider =
    StateNotifierProvider<
      CommitmentsNotifier,
      AsyncValue<List<CommitmentModel>>
    >((ref) {
      return CommitmentsNotifier(ref);
    });
