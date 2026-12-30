import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Controls visibility of local developer / parser debugging screens and routes.
/// Always disabled in release builds (`kReleaseMode == true`).
final debugToolsEnabledProvider = Provider<bool>((ref) => !kReleaseMode);
