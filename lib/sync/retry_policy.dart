import 'dart:math';

/// Exponential backoff with a cap and jitter.
///
/// attempt 1 -> base, 2 -> 2x, 3 -> 4x ... up to [max]. Jitter spreads
/// retries so a team of agents coming back into coverage doesn't hit the
/// server in lockstep.
///
/// There is deliberately no "give up" limit: a visit must never be dropped.
/// It just waits at most [max] between attempts, and connectivity or
/// app-resume events trigger an immediate retry anyway.
class RetryPolicy {
  RetryPolicy({
    this.base = const Duration(seconds: 5),
    this.max = const Duration(minutes: 5),
    this.jitter = 0.2,
    Random? random,
  }) : _random = random ?? Random();

  final Duration base;
  final Duration max;

  /// 0.2 means ±20%.
  final double jitter;
  final Random _random;

  Duration delayFor(int attempt) {
    assert(attempt >= 1);
    final exponent = min(attempt - 1, 20); // avoid overflow
    final raw = base.inMilliseconds * pow(2, exponent);
    final capped = min(raw, max.inMilliseconds).toDouble();
    final spread =
        jitter == 0 ? 0.0 : (_random.nextDouble() * 2 - 1) * jitter * capped;
    return Duration(milliseconds: (capped + spread).round());
  }
}
