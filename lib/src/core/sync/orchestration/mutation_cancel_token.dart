import 'dart:async';

class MutationCancelToken {
  bool _isCancelled = false;
  bool get isCancelled => _isCancelled;

  final Completer<void> _completer = Completer<void>();
  Future<void> get whenCancelled => _completer.future;

  void cancel([String? reason]) {
    if (_isCancelled) return;
    _isCancelled = true;
    _completer.complete();
  }

  void throwIfCancelled() {
    if (_isCancelled) {
      throw MutationCancelledException('Mutation was cancelled.');
    }
  }
}

class MutationCancelledException implements Exception {
  final String message;
  MutationCancelledException(this.message);
  @override
  String toString() => 'MutationCancelledException: $message';
}
