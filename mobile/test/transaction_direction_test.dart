import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/money/sar_money.dart';
import 'package:mobile/features/bank_parser/data/models/field_confidence.dart';
import 'package:mobile/features/bank_parser/data/models/parsed_bank_transaction.dart';
import 'package:mobile/features/bank_parser/data/models/transaction_direction.dart';
import 'package:mobile/features/home/data/models/dashboard_model.dart';
import 'package:mobile/features/home/presentation/dashboard_provider.dart';
import 'package:mobile/features/home/presentation/home_screen.dart';
import 'package:mobile/features/transactions/data/models/transaction_model.dart';
import 'package:mobile/features/transactions/presentation/transaction_details_screen.dart';
import 'package:mobile/features/transactions/presentation/transactions_provider.dart';
import 'package:mobile/features/transactions/presentation/transactions_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

void main() {
  final syntheticDate = DateTime.utc(2026, 1, 15, 8, 30);

  group('Task 1.12 — FIN-002/I01 Transaction Direction Mapping (All 17 Types)', () {
    const expectedDirections = <int, TransactionDirection>{
      TransactionTypeCode.purchase: TransactionDirection.outDir, // 0
      TransactionTypeCode.transferIn: TransactionDirection.inDir, // 1
      TransactionTypeCode.transferOut: TransactionDirection.outDir, // 2
      TransactionTypeCode.localTransfer: TransactionDirection.outDir, // 3
      TransactionTypeCode.billPayment: TransactionDirection.outDir, // 4
      TransactionTypeCode.posPurchase: TransactionDirection.outDir, // 5
      TransactionTypeCode.onlinePurchase: TransactionDirection.outDir, // 6
      TransactionTypeCode.atmWithdrawal: TransactionDirection.outDir, // 7
      TransactionTypeCode.refund: TransactionDirection.inDir, // 8
      TransactionTypeCode.fee: TransactionDirection.outDir, // 9
      TransactionTypeCode.salary: TransactionDirection.inDir, // 10
      TransactionTypeCode.deposit: TransactionDirection.inDir, // 11
      TransactionTypeCode.trafficFine: TransactionDirection.outDir, // 12
      TransactionTypeCode.governmentPayment: TransactionDirection.outDir, // 13
      TransactionTypeCode.subscription: TransactionDirection.outDir, // 14
      TransactionTypeCode.balanceAdjustment: TransactionDirection.neutral, // 15
      TransactionTypeCode.unknown: TransactionDirection.neutral, // 16
    };

    test('covers all 17 backend TransactionType enum values explicitly', () {
      expect(expectedDirections.length, 17);
      expect(TransactionTypeCode.allSupported.length, 17);

      for (final entry in expectedDirections.entries) {
        final tx = TransactionModel(
          id: 'tx-${entry.key}',
          walletId: 'wallet-synthetic',
          transactionType: entry.key,
          amountMinor: 12550,
          merchant: 'Synthetic Merchant ${entry.key}',
          transactionDate: syntheticDate,
        );

        expect(
          tx.resolvedDirection,
          entry.value,
          reason: 'Type ${entry.key} must resolve to ${entry.value.code}',
        );
        expect(tx.isIncome, entry.value == TransactionDirection.inDir);
        expect(tx.isExpense, entry.value == TransactionDirection.outDir);
        expect(tx.isNeutral, entry.value == TransactionDirection.neutral);
      }
    });

    test('specifically fixes FIN-002 four regressed types (4, 6, 10, 11)', () {
      final billPayment = TransactionModel.fromJson({
        'id': 'tx-4',
        'walletId': 'w-1',
        'transactionType': 4,
        'amount': 287.50,
        'merchant': 'Synthetic Utility',
        'transactionDate': syntheticDate.toIso8601String(),
      });
      final onlinePurchase = TransactionModel.fromJson({
        'id': 'tx-6',
        'walletId': 'w-1',
        'transactionType': 6,
        'amount': 199.99,
        'merchant': 'Synthetic Store',
        'transactionDate': syntheticDate.toIso8601String(),
      });
      final salary = TransactionModel.fromJson({
        'id': 'tx-10',
        'walletId': 'w-1',
        'transactionType': 10,
        'amount': 9500.00,
        'merchant': 'Synthetic Employer',
        'transactionDate': syntheticDate.toIso8601String(),
      });
      final deposit = TransactionModel.fromJson({
        'id': 'tx-11',
        'walletId': 'w-1',
        'transactionType': 11,
        'amount': 1500.00,
        'merchant': 'Synthetic Cash Deposit',
        'transactionDate': syntheticDate.toIso8601String(),
      });

      expect(billPayment.isExpense, isTrue);
      expect(billPayment.isIncome, isFalse);
      expect(billPayment.signedAmountDisplay('SAR'), '- 287.50 SAR');

      expect(onlinePurchase.isExpense, isTrue);
      expect(onlinePurchase.isIncome, isFalse);
      expect(onlinePurchase.signedAmountDisplay('SAR'), '- 199.99 SAR');

      expect(salary.isIncome, isTrue);
      expect(salary.isExpense, isFalse);
      expect(salary.signedAmountDisplay('SAR'), '+ 9500.00 SAR');

      expect(deposit.isIncome, isTrue);
      expect(deposit.isExpense, isFalse);
      expect(deposit.signedAmountDisplay('SAR'), '+ 1500.00 SAR');
    });

    test('honors server direction and guards legacy dashboard default OUT', () {
      // Authoritative Phase 1.11 server response
      final serverSalary = TransactionModel.fromJson({
        'id': 'tx-srv-10',
        'walletId': 'w-1',
        'transactionType': 10,
        'amount': 8000,
        'fee': 0,
        'totalDebit': 0,
        'totalCredit': 8000,
        'direction': 'IN',
        'merchant': 'Employer',
        'transactionDate': syntheticDate.toIso8601String(),
      });
      expect(serverSalary.isIncome, isTrue);
      expect(serverSalary.effectiveTotalCreditMinor, 800000);
      expect(serverSalary.effectiveTotalDebitMinor, 0);

      // Legacy DashboardEndpoints projection that omits Direction -> C# default "OUT" with zero totals
      final legacyDashboardSalary = TransactionModel.fromJson({
        'id': 'tx-dash-10',
        'walletId': 'w-1',
        'transactionType': 10,
        'amount': 8000,
        'fee': 0,
        'totalDebit': 0,
        'totalCredit': 0,
        'direction': 'OUT',
        'merchant': 'Employer',
        'transactionDate': syntheticDate.toIso8601String(),
      });
      expect(legacyDashboardSalary.isIncome, isTrue);

      // BalanceAdjustment with explicit server direction IN
      final adjustmentIn = TransactionModel.fromJson({
        'id': 'tx-adj-in',
        'walletId': 'w-1',
        'transactionType': 15,
        'amount': 50.25,
        'totalCredit': 50.25,
        'direction': 'IN',
        'merchant': 'Adjustment',
        'transactionDate': syntheticDate.toIso8601String(),
      });
      expect(adjustmentIn.isIncome, isTrue);

      // Unrecognized future type code falls back safely to neutral (not derived from enum order)
      final futureType = TransactionModel.fromJson({
        'id': 'tx-99',
        'walletId': 'w-1',
        'transactionType': 99,
        'amount': 10,
        'merchant': 'Future',
        'transactionDate': syntheticDate.toIso8601String(),
      });
      expect(futureType.isNeutral, isTrue);
      expect(futureType.isIncome, isFalse);
      expect(futureType.isExpense, isFalse);
      expect(futureType.signedAmountDisplay('SAR'), '10.00 SAR');
    });

    test('SarMoney decimal-safe parsing and formatting avoids float drift', () {
      expect(SarMoney.tryParseStrictInputMinor('19.99'), 1999);
      expect(SarMoney.tryParseStrictInputMinor('٠.١٠'), 10);
      expect(SarMoney.tryParseStrictInputMinor('١٬٢٥٠٫٥٠'), 125050);
      expect(SarMoney.tryParseStrictInputMinor('12.345'), isNull);
      expect(SarMoney.tryParseStrictInputMinor('-5.00'), isNull);

      final sumMinor = SarMoney.add(
        SarMoney.tryParseStrictInputMinor('0.10')!,
        SarMoney.tryParseStrictInputMinor('0.20')!,
      );
      expect(sumMinor, 30);
      expect(SarMoney.formatMinor(sumMinor), '0.30');

      final txWithFee = TransactionModel.fromJson({
        'id': 'tx-fee',
        'walletId': 'w-1',
        'transactionType': TransactionTypeCode.localTransfer,
        'amount': 200.10,
        'fee': 5.75,
        'direction': 'OUT',
        'totalDebit': 205.85,
        'merchant': 'Synthetic Transfer',
        'transactionDate': syntheticDate.toIso8601String(),
      });
      expect(txWithFee.amountMinor, 20010);
      expect(txWithFee.feeMinor, 575);
      expect(txWithFee.effectiveTotalDebitMinor, 20585);
      expect(txWithFee.formattedTotalDebit, '205.85');
    });

    test('ParsedBankTransactionDto matches neutral and directional contract', () {
      final adj = ParsedBankTransactionDto(
        bank: 'SyntheticBank',
        transactionType: 'BALANCE_ADJUSTMENT',
        amount: 100.0,
        merchant: 'Adjustment',
        transactionDate: syntheticDate,
        category: 'Other',
        confidence: const FieldConfidence(
          overall: 1.0,
          amount: 1.0,
          merchant: 1.0,
          date: 1.0,
          transactionType: 1.0,
        ),
        messageHash: 'hash-adj',
      );
      expect(adj.isNeutral, isTrue);
      expect(adj.totalDebit, 0.0);
      expect(adj.totalCredit, 0.0);

      final localTransfer = ParsedBankTransactionDto(
        bank: 'SyntheticBank',
        transactionType: 'LOCAL_TRANSFER',
        amount: 100.10,
        fee: 0.20,
        merchant: 'Beneficiary',
        transactionDate: syntheticDate,
        category: 'Transfer',
        confidence: const FieldConfidence(
          overall: 1.0,
          amount: 1.0,
          merchant: 1.0,
          date: 1.0,
          transactionType: 1.0,
        ),
        messageHash: 'hash-lt',
      );
      expect(localTransfer.isExpense, isTrue);
      expect(localTransfer.totalDebit, 100.30);
    });
  });

  group('Task 1.12 — Consistent Direction Rendering Across Screens (AR RTL & EN LTR)', () {
    Widget wrapWithApp(Widget child, List<Override> overrides, Locale locale) {
      return ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          locale: locale,
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: child,
        ),
      );
    }

    final fixtureList = <TransactionModel>[
      TransactionModel(
        id: 'tx-salary',
        walletId: 'w-1',
        transactionType: TransactionTypeCode.salary,
        amountMinor: 950000,
        merchant: 'Synthetic Employer',
        categoryNameAr: 'راتب',
        categoryNameEn: 'Salary',
        transactionDate: syntheticDate,
      ),
      TransactionModel(
        id: 'tx-bill',
        walletId: 'w-1',
        transactionType: TransactionTypeCode.billPayment,
        amountMinor: 25075,
        feeMinor: 250,
        merchant: 'Synthetic Utility',
        categoryNameAr: 'فواتير',
        categoryNameEn: 'Bills',
        transactionDate: syntheticDate,
      ),
      TransactionModel(
        id: 'tx-online',
        walletId: 'w-1',
        transactionType: TransactionTypeCode.onlinePurchase,
        amountMinor: 14900,
        merchant: 'Synthetic Online Shop',
        categoryNameAr: 'تسوق',
        categoryNameEn: 'Shopping',
        transactionDate: syntheticDate,
      ),
      TransactionModel(
        id: 'tx-deposit',
        walletId: 'w-1',
        transactionType: TransactionTypeCode.deposit,
        amountMinor: 60000,
        merchant: 'Synthetic ATM Deposit',
        categoryNameAr: 'إيداع',
        categoryNameEn: 'Deposit',
        transactionDate: syntheticDate,
      ),
    ];

    testWidgets('TransactionsScreen filters and signs Salary/Deposit as + and Bill/Online as - (AR RTL)', (tester) async {
      await tester.pumpWidget(
        wrapWithApp(
          const TransactionsScreen(),
          [transactionsProvider.overrideWith((ref) async => fixtureList)],
          const Locale('ar'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('+ 9500.00 ر.س'), findsOneWidget);
      expect(find.text('+ 600.00 ر.س'), findsOneWidget);
      expect(find.text('- 250.75 ر.س'), findsOneWidget);
      expect(find.text('- 149.00 ر.س'), findsOneWidget);
      expect(find.text('رسوم 2.50 ر.س'), findsOneWidget);

      // Tap Incomes filter chip
      await tester.tap(find.text('الدخل'));
      await tester.pumpAndSettle();
      expect(find.text('Synthetic Employer'), findsOneWidget);
      expect(find.text('Synthetic ATM Deposit'), findsOneWidget);
      expect(find.text('Synthetic Utility'), findsNothing);
      expect(find.text('Synthetic Online Shop'), findsNothing);

      // Tap Expenses filter chip
      await tester.tap(find.text('المصروفات'));
      await tester.pumpAndSettle();
      expect(find.text('Synthetic Utility'), findsOneWidget);
      expect(find.text('Synthetic Online Shop'), findsOneWidget);
      expect(find.text('Synthetic Employer'), findsNothing);
      expect(find.text('Synthetic ATM Deposit'), findsNothing);
    });

    testWidgets('TransactionDetailsScreen shows direction, fee and total debit (EN LTR)', (tester) async {
      await tester.pumpWidget(
        wrapWithApp(
          const TransactionDetailsScreen(transactionId: 'tx-bill'),
          [transactionsProvider.overrideWith((ref) async => fixtureList)],
          const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('- 250.75 SAR'), findsOneWidget);
      expect(find.text('Expense'), findsOneWidget);
      expect(find.text('2.50 SAR'), findsOneWidget);
      expect(find.text('253.25 SAR'), findsOneWidget);
    });

    testWidgets('HomeScreen displays Salary as + and Bill as - from recentTransactions', (tester) async {
      final dashboard = DashboardModel(
        currentBalance: 10000,
        spentToday: 399.75,
        dailyLimit: 200,
        expectedTomorrow: 150,
        budgetHealth: 'Healthy',
        recentTransactions: fixtureList,
        spendingByCategory: const [],
        aiInsightAr: 'ملخص',
        aiInsightEn: 'Summary',
      );

      await tester.pumpWidget(
        wrapWithApp(
          const HomeScreen(),
          [dashboardProvider.overrideWith((ref) async => dashboard)],
          const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('+ 9500.00 SAR'), findsOneWidget);
      expect(find.text('- 250.75 SAR'), findsOneWidget);
      expect(find.text('- 149.00 SAR'), findsOneWidget);
      expect(find.text('+ 600.00 SAR'), findsOneWidget);
    });
  });
}
