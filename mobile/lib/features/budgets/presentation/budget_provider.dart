import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../data/models/budget_model.dart';

final budgetsProvider = FutureProvider<List<BudgetModel>>((ref) async {
  final dio = ref.watch(dioProvider);

  final res = await dio.get('/budgets');
  final data = res.data;
  if (data is! List) {
    throw const FormatException('Invalid budgets response payload');
  }
  return data
      .map((e) => BudgetModel.fromJson(Map<String, dynamic>.from(e as Map)))
      .toList();
});
