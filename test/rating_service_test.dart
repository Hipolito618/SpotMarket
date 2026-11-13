import 'package:flutter_test/flutter_test.dart';
import 'package:spot_market/services/rating_service.dart';

void main() {
  group('RatingSummary', () {
    test('calculates the average and count of valid ratings', () {
      final summary = RatingSummary.fromRatings([5, 4, '3', 0, 6, 'invalid']);

      expect(summary.average, 4);
      expect(summary.count, 3);
    });

    test('returns an empty summary when there are no ratings', () {
      final summary = RatingSummary.fromRatings([]);

      expect(summary.average, 0);
      expect(summary.count, 0);
    });
  });
}
