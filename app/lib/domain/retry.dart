import 'dart:async';

typedef Sleep = Future<void> Function(Duration);

Future<void> realSleep(Duration d) => Future<void>.delayed(d);

/// Повторяет [action], пока [retryIf] считает ошибку временной.
/// Число повторов — длина [delays]; после них бросается последняя ошибка.
///
/// Повторять можно только идемпотентное действие: спин с тем же id.
Future<T> retry<T>(
  Future<T> Function() action, {
  required bool Function(Object error) retryIf,
  List<Duration> delays = const [
    Duration(milliseconds: 500),
    Duration(seconds: 1),
    Duration(seconds: 2),
  ],
  void Function(int attempt, Object error)? onRetry,
  Sleep sleep = realSleep,
}) async {
  for (var attempt = 0; ; attempt++) {
    try {
      return await action();
    } on Object catch (e) {
      if (attempt >= delays.length || !retryIf(e)) rethrow;
      onRetry?.call(attempt + 1, e);
      await sleep(delays[attempt]);
    }
  }
}
