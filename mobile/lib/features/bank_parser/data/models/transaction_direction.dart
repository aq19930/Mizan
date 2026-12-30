enum TransactionDirection {
  inDir,
  outDir,
  neutral;

  String get code {
    switch (this) {
      case TransactionDirection.inDir:
        return 'IN';
      case TransactionDirection.outDir:
        return 'OUT';
      case TransactionDirection.neutral:
        return 'NEUTRAL';
    }
  }

  static TransactionDirection? tryFromCode(String? code) {
    if (code == null) return null;
    switch (code.trim().toUpperCase()) {
      case 'IN':
        return TransactionDirection.inDir;
      case 'OUT':
        return TransactionDirection.outDir;
      case 'NEUTRAL':
        return TransactionDirection.neutral;
      default:
        return null;
    }
  }

  static TransactionDirection fromCode(String? code) {
    return tryFromCode(code) ?? TransactionDirection.neutral;
  }
}