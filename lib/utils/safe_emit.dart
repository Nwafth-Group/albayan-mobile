// ============================================
// FILE: lib/utils/safe_emit.dart
// ============================================

import 'package:flutter_bloc/flutter_bloc.dart';

/// Drops states emitted after the cubit was closed.
///
/// Requests often finish after their screen is gone (back navigation, a
/// language change or logout rebuilding the app); emitting then throws
/// "Bad state: Cannot emit new states after calling close".
mixin SafeEmitMixin<S> on BlocBase<S> {
  @override
  void emit(S state) {
    if (isClosed) return;
    super.emit(state);
  }
}
