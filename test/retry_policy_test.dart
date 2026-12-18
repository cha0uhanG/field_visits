import 'dart:math';

import 'package:field_visits/sync/retry_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RetryPolicy', () {
    test('doubles each attempt and caps at max', () {
      final policy = RetryPolicy(
        base: const Duration(seconds: 5),
        max: const Duration(minutes: 1),
        jitter: 0,
      );
      expect(policy.delayFor(1), const Duration(seconds: 5));
      expect(policy.delayFor(2), const Duration(seconds: 10));
      expect(policy.delayFor(3), const Duration(seconds: 20));
      expect(policy.delayFor(4), const Duration(seconds: 40));
      expect(policy.delayFor(5), const Duration(minutes: 1));
      expect(policy.delayFor(500), const Duration(minutes: 1));
    });

    test('jitter stays within the configured band', () {
      final policy = RetryPolicy(
        base: const Duration(seconds: 10),
        jitter: 0.2,
        random: Random(42),
      );
      for (var i = 0; i < 200; i++) {
        final ms = policy.delayFor(1).inMilliseconds;
        expect(ms, inInclusiveRange(8000, 12000));
      }
    });
  });
}
