import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../data/models/transaction_model.dart';

final transactionsProvider = FutureProvider<List<TransactionModel>>((
  ref,
) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get('/transactions');
  final data = response.data as List<dynamic>;
  return data
      .map((json) => TransactionModel.fromJson(json as Map<String, dynamic>))
      .toList();
});
