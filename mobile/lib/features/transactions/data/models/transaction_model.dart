import 'package:mobile/core/money/sar_money.dart';
import 'package:mobile/features/bank_parser/data/models/transaction_direction.dart';

/// Canonical backend `Mizan.Domain.Enums.TransactionType` integer codes.
///
/// Never derive financial direction from enum ordering; always resolve through
/// [TransactionModel.directionByTypeCode] or the explicit server `direction`.
class TransactionTypeCode {
  TransactionTypeCode._();

  static const int purchase = 0;
  static const int transferIn = 1;
  static const int transferOut = 2;
  static const int localTransfer = 3;
  static const int billPayment = 4;
  static const int posPurchase = 5;
  static const int onlinePurchase = 6;
  static const int atmWithdrawal = 7;
  static const int refund = 8;
  static const int fee = 9;
  static const int salary = 10;
  static const int deposit = 11;
  static const int trafficFine = 12;
  static const int governmentPayment = 13;
  static const int subscription = 14;
  static const int balanceAdjustment = 15;
  static const int unknown = 16;

  static const List<int> allSupported = <int>[
    purchase,
    transferIn,
    transferOut,
    localTransfer,
    billPayment,
    posPurchase,
    onlinePurchase,
    atmWithdrawal,
    refund,
    fee,
    salary,
    deposit,
    trafficFine,
    governmentPayment,
    subscription,
    balanceAdjustment,
    unknown,
  ];
}

class TransactionModel {
  /// Explicit backend-aligned direction mapping for every supported
  /// `Mizan.Domain.Enums.TransactionType` value (0..16).
  static const Map<int, TransactionDirection> directionByTypeCode = {
    TransactionTypeCode.purchase: TransactionDirection.outDir,
    TransactionTypeCode.transferIn: TransactionDirection.inDir,
    TransactionTypeCode.transferOut: TransactionDirection.outDir,
    TransactionTypeCode.localTransfer: TransactionDirection.outDir,
    TransactionTypeCode.billPayment: TransactionDirection.outDir,
    TransactionTypeCode.posPurchase: TransactionDirection.outDir,
    TransactionTypeCode.onlinePurchase: TransactionDirection.outDir,
    TransactionTypeCode.atmWithdrawal: TransactionDirection.outDir,
    TransactionTypeCode.refund: TransactionDirection.inDir,
    TransactionTypeCode.fee: TransactionDirection.outDir,
    TransactionTypeCode.salary: TransactionDirection.inDir,
    TransactionTypeCode.deposit: TransactionDirection.inDir,
    TransactionTypeCode.trafficFine: TransactionDirection.outDir,
    TransactionTypeCode.governmentPayment: TransactionDirection.outDir,
    TransactionTypeCode.subscription: TransactionDirection.outDir,
    TransactionTypeCode.balanceAdjustment: TransactionDirection.neutral,
    TransactionTypeCode.unknown: TransactionDirection.neutral,
  };

  /// Explicit mapping for string transaction type names (e.g. detected / SMS API).
  static const Map<String, TransactionDirection> directionByTypeName = {
    'PURCHASE': TransactionDirection.outDir,
    'TRANSFER_IN': TransactionDirection.inDir,
    'TRANSFER_OUT': TransactionDirection.outDir,
    'LOCAL_TRANSFER': TransactionDirection.outDir,
    'BILL_PAYMENT': TransactionDirection.outDir,
    'POS_PURCHASE': TransactionDirection.outDir,
    'ONLINE_PURCHASE': TransactionDirection.outDir,
    'ATM_WITHDRAWAL': TransactionDirection.outDir,
    'REFUND': TransactionDirection.inDir,
    'FEE': TransactionDirection.outDir,
    'SALARY': TransactionDirection.inDir,
    'DEPOSIT': TransactionDirection.inDir,
    'TRAFFIC_FINE': TransactionDirection.outDir,
    'GOVERNMENT_PAYMENT': TransactionDirection.outDir,
    'SUBSCRIPTION': TransactionDirection.outDir,
    'BALANCE_ADJUSTMENT': TransactionDirection.neutral,
    'UNKNOWN': TransactionDirection.neutral,
  };

  final String id;
  final String walletId;
  final int transactionType;
  final int amountMinor;
  final int feeMinor;
  final int totalDebitMinor;
  final int totalCreditMinor;
  final String? serverDirection;
  final TransactionDirection resolvedDirection;
  final String currency;
  final String merchant;
  final String? categoryId;
  final String? categoryNameAr;
  final String? categoryNameEn;
  final String? categoryIcon;
  final String? categoryColorHex;
  final DateTime transactionDate;
  final int source; // 0 = Manual, 1 = SMS Auto
  final double confidence;
  final bool isVerified;
  final String? notes;
  final String? referenceNumber;

  TransactionModel({
    required this.id,
    required this.walletId,
    required this.transactionType,
    double? amount,
    int? amountMinor,
    double? fee,
    int? feeMinor,
    double? totalDebit,
    int? totalDebitMinor,
    double? totalCredit,
    int? totalCreditMinor,
    String? direction,
    this.currency = 'SAR',
    required this.merchant,
    this.categoryId,
    this.categoryNameAr,
    this.categoryNameEn,
    this.categoryIcon,
    this.categoryColorHex,
    required this.transactionDate,
    this.source = 0,
    this.confidence = 1.0,
    this.isVerified = true,
    this.notes,
    this.referenceNumber,
  })  : amountMinor = amountMinor ?? SarMoney.parseMinorOrZero(amount),
        feeMinor = feeMinor ?? SarMoney.parseMinorOrZero(fee),
        totalDebitMinor =
            totalDebitMinor ?? SarMoney.parseMinorOrZero(totalDebit),
        totalCreditMinor =
            totalCreditMinor ?? SarMoney.parseMinorOrZero(totalCredit),
        serverDirection = direction,
        resolvedDirection = resolveDirection(
          transactionType: transactionType,
          serverDirection: direction,
          totalDebitMinor:
              totalDebitMinor ?? SarMoney.parseMinorOrZero(totalDebit),
          totalCreditMinor:
              totalCreditMinor ?? SarMoney.parseMinorOrZero(totalCredit),
        );

  /// Fallback direction lookup strictly by explicit contract map.
  static TransactionDirection directionForType(int typeCode) =>
      directionByTypeCode[typeCode] ?? TransactionDirection.neutral;

  static TransactionDirection directionForTypeName(String? typeName) {
    if (typeName == null) return TransactionDirection.neutral;
    return directionByTypeName[typeName.trim().toUpperCase()] ??
        TransactionDirection.neutral;
  }

  /// Resolves direction using server-provided `direction` when authoritative,
  /// while guarding against legacy DTO projections (such as Dashboard recent
  /// items) that omit `Direction` and inherit the C# record default `"OUT"`
  /// with zeroed totals (`totalDebit == 0 && totalCredit == 0`).
  static TransactionDirection resolveDirection({
    required int transactionType,
    String? serverDirection,
    int totalDebitMinor = 0,
    int totalCreditMinor = 0,
  }) {
    final mapped = directionForType(transactionType);
    final parsedServer = TransactionDirection.tryFromCode(serverDirection);

    if (parsedServer == null) {
      return mapped;
    }

    final isLegacyDefaultOut = parsedServer == TransactionDirection.outDir &&
        totalDebitMinor == 0 &&
        totalCreditMinor == 0 &&
        mapped != TransactionDirection.outDir;

    if (isLegacyDefaultOut) {
      return mapped;
    }

    return parsedServer;
  }

  /// Legacy numeric getter backed by integer minor units for existing readers.
  double get amount => SarMoney.toApiJsonNumber(amountMinor);
  double get fee => SarMoney.toApiJsonNumber(feeMinor);
  double get totalDebit => SarMoney.toApiJsonNumber(effectiveTotalDebitMinor);
  double get totalCredit => SarMoney.toApiJsonNumber(effectiveTotalCreditMinor);

  int get effectiveTotalDebitMinor {
    if (totalDebitMinor > 0) return totalDebitMinor;
    return isExpense ? SarMoney.add(amountMinor, feeMinor) : 0;
  }

  int get effectiveTotalCreditMinor {
    if (totalCreditMinor > 0) return totalCreditMinor;
    return isIncome ? amountMinor : 0;
  }

  bool get isIncome => resolvedDirection == TransactionDirection.inDir;
  bool get isExpense => resolvedDirection == TransactionDirection.outDir;
  bool get isNeutral => resolvedDirection == TransactionDirection.neutral;

  String get signPrefix {
    switch (resolvedDirection) {
      case TransactionDirection.inDir:
        return '+';
      case TransactionDirection.outDir:
        return '-';
      case TransactionDirection.neutral:
        return '';
    }
  }

  String get formattedAmount => SarMoney.formatMinor(amountMinor);
  String get formattedFee => SarMoney.formatMinor(feeMinor);
  String get formattedTotalDebit =>
      SarMoney.formatMinor(effectiveTotalDebitMinor);
  String get formattedTotalCredit =>
      SarMoney.formatMinor(effectiveTotalCreditMinor);

  /// Formats the display amount with direction sign (`+`, `-`, or none for neutral).
  String signedAmountDisplay(String currencyLabel) {
    final prefix = signPrefix;
    if (prefix.isEmpty) {
      return '$formattedAmount $currencyLabel';
    }
    return '$prefix $formattedAmount $currencyLabel';
  }

  factory TransactionModel.fromJson(Map<String, dynamic> json) {
    final rawType = json['transactionType'];
    final parsedType = rawType is int
        ? rawType
        : int.tryParse(rawType?.toString() ?? '') ??
            TransactionTypeCode.unknown;

    return TransactionModel(
      id: json['id']?.toString() ?? '',
      walletId: json['walletId']?.toString() ?? '',
      transactionType: parsedType,
      amountMinor: SarMoney.parseMinorOrZero(json['amount']),
      feeMinor: SarMoney.parseMinorOrZero(json['fee']),
      totalDebitMinor: SarMoney.parseMinorOrZero(json['totalDebit']),
      totalCreditMinor: SarMoney.parseMinorOrZero(json['totalCredit']),
      direction: json['direction']?.toString(),
      currency: json['currency']?.toString() ?? 'SAR',
      merchant: json['merchant']?.toString() ?? '',
      categoryId: json['categoryId']?.toString(),
      categoryNameAr: json['categoryNameAr']?.toString(),
      categoryNameEn: json['categoryNameEn']?.toString(),
      categoryIcon: json['categoryIcon']?.toString(),
      categoryColorHex: json['categoryColorHex']?.toString(),
      transactionDate: json['transactionDate'] != null
          ? (DateTime.tryParse(json['transactionDate'].toString()) ??
              DateTime.now())
          : DateTime.now(),
      source: json['source'] is int
          ? json['source'] as int
          : int.tryParse(json['source']?.toString() ?? '') ?? 0,
      confidence: (json['confidence'] as num?)?.toDouble() ?? 1.0,
      isVerified: json['isVerified'] as bool? ?? true,
      notes: json['notes']?.toString(),
      referenceNumber: json['referenceNumber']?.toString(),
    );
  }
}
