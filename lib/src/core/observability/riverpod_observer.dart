import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app_logger.dart';

base class RiverpodLoggingObserver extends ProviderObserver {
  final AppLogger _logger;

  RiverpodLoggingObserver(this._logger);

  @override
  void didAddProvider(ProviderObserverContext context, Object? value) {
    final provider = context.provider;
    _logger.debug('Provider added: ${provider.name ?? provider.runtimeType}', tags: {
      'provider_name': provider.name ?? provider.runtimeType.toString(),
      'event': 'didAddProvider',
    });
  }

  @override
  void didUpdateProvider(ProviderObserverContext context, Object? previousValue, Object? newValue) {
    final provider = context.provider;
    _logger.debug('Provider updated: ${provider.name ?? provider.runtimeType}', tags: {
      'provider_name': provider.name ?? provider.runtimeType.toString(),
      'event': 'didUpdateProvider',
    });
  }

  @override
  void didDisposeProvider(ProviderObserverContext context) {
    final provider = context.provider;
    _logger.debug('Provider disposed: ${provider.name ?? provider.runtimeType}', tags: {
      'provider_name': provider.name ?? provider.runtimeType.toString(),
      'event': 'didDisposeProvider',
    });
  }

  @override
  void providerDidFail(ProviderObserverContext context, Object error, StackTrace stackTrace) {
    final provider = context.provider;
    _logger.error('Provider failed: ${provider.name ?? provider.runtimeType}', error: error, stackTrace: stackTrace, tags: {
      'provider_name': provider.name ?? provider.runtimeType.toString(),
      'event': 'providerDidFail',
    });
  }
}
