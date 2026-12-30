import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/money/sar_money.dart';
import '../../../core/network/dio_client.dart';
import '../data/models/transaction_model.dart';

class WalletSummaryModel {
  final String id;
  final String name;
  final int currentBalanceMinor;
  final String currency;

  const WalletSummaryModel({
    required this.id,
    required this.name,
    required this.currentBalanceMinor,
    this.currency = 'SAR',
  });

  String get formattedBalance => SarMoney.formatMinor(currentBalanceMinor);

  factory WalletSummaryModel.fromJson(Map<String, dynamic> json) {
    return WalletSummaryModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      currentBalanceMinor: SarMoney.parseMinorOrZero(json['currentBalance']),
      currency: json['currency']?.toString() ?? 'SAR',
    );
  }
}

final walletsProvider = FutureProvider<List<WalletSummaryModel>>((ref) async {
  final dio = ref.watch(dioProvider);
  final response = await dio.get('/wallets');
  final data = response.data as List<dynamic>;
  return data
      .map((json) => WalletSummaryModel.fromJson(json as Map<String, dynamic>))
      .toList();
});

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
