import 'package:butine/ui/core/relative_date.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Local times: the reader's day, wherever the test runs.
  final now = DateTime(2026, 11, 10, 9, 30);

  String ago(Duration d) => relativeDate(now.subtract(d), now: now);

  test('under a minute is Just now', () {
    expect(ago(const Duration(seconds: 40)), 'Just now');
  });

  test('a time a little ahead of the clock is Just now', () {
    expect(ago(const Duration(minutes: -3)), 'Just now');
  });

  test('under an hour counts minutes', () {
    expect(ago(const Duration(minutes: 1)), '1m ago');
    expect(ago(const Duration(minutes: 59)), '59m ago');
  });

  test('under a day counts hours', () {
    expect(ago(const Duration(hours: 1)), '1h ago');
    expect(ago(const Duration(hours: 6, minutes: 50)), '6h ago');
    expect(ago(const Duration(hours: 23)), '23h ago');
  });

  test('the day before, past 24 hours, is Yesterday', () {
    expect(relativeDate(DateTime(2026, 11, 9, 8), now: now), 'Yesterday');
  });

  test('within a week counts days', () {
    expect(relativeDate(DateTime(2026, 11, 8, 23), now: now), '2 days ago');
    expect(relativeDate(DateTime(2026, 11, 4, 12), now: now), '6 days ago');
  });

  test('older shows the day, with the year only when it differs', () {
    expect(relativeDate(DateTime(2026, 11, 3, 12), now: now), 'Nov 3');
    expect(relativeDate(DateTime(2025, 12, 24), now: now), 'Dec 24, 2025');
  });

  test('a UTC time is read in local time', () {
    final when = now.subtract(const Duration(hours: 2)).toUtc();
    expect(relativeDate(when, now: now), '2h ago');
  });
}
