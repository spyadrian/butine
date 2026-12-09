import '../../data/api/butine_api.dart';

/// What a paper's kicker reads: « affiliation · category », the category
/// alone when the affiliation is unknown, null when both are missing.
String? paperKicker(FeedPaperOut paper) {
  final parts = [
    ?paper.affiliation.asString,
    paper.primaryCategory,
  ].where((part) => part.trim().isNotEmpty);
  return parts.isEmpty ? null : parts.join(' · ');
}
