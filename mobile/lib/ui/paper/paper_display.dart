import '../../data/api/butine_api.dart';

/// How a paper reads wherever it is shown: on a card, on its own screen,
/// in a drawer's « Latest papers ».
extension PaperDisplay on FeedPaperOut {
  /// When it came out; some papers have no publication date, so when Butine
  /// read them.
  DateTime get date => publishedAt.asString ?? fetchedAt;

  /// What leads: the headline, the title until it has one.
  String get displayTitle => headline.asString ?? title;

  /// The original title, shown under the headline; null when the title
  /// already leads.
  String? get originalTitle => headline.asString == null ? null : title;

  /// « affiliation · category », the category alone when the affiliation is
  /// unknown, null when both are missing.
  String? get kicker {
    final parts = [
      ?affiliation.asString,
      primaryCategory,
    ].where((part) => part.trim().isNotEmpty);
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// « Chen, Müller, Rossi »: the last names of the first three authors.
  String get shortAuthors {
    final names = [
      for (final a in authors.take(3)) a.trim().split(RegExp(r'\s+')).last,
    ].join(', ');
    return authors.length > 3 ? '$names et al.' : names;
  }
}
