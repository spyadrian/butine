import 'package:butine/data/api/butine_api.dart';
import 'package:butine/ui/core/components.dart';
import 'package:butine/ui/core/theme.dart';
import 'package:butine/ui/feed/paper_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'feed_test.dart' show paper;

/// paper(0), with what the backend knows of its headline and affiliation.
FeedPaperOut paperWith({
  String? headline,
  String? affiliation,
  String primaryCategory = 'cs.LG',
}) => FeedPaperOut.fromJson({
  ...paper(0).toJson(),
  'headline': headline,
  'affiliation': affiliation,
  'primary_category': primaryCategory,
});

void main() {
  // paper() was published at midnight UTC on Nov 10.
  final now = DateTime.utc(2026, 11, 10, 6);

  Future<void> pumpCard(
    WidgetTester tester,
    FeedPaperOut p, {
    VoidCallback? onTap,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: lightTheme,
      home: Scaffold(
        body: PaperCard(paper: p, now: now, onTap: onTap),
      ),
    ),
  );

  FeedPaperOut with_(Map<String, Object?> fields) =>
      FeedPaperOut.fromJson({...paper(0).toJson(), ...fields});

  testWidgets('shows the title and how long ago it was published', (
    tester,
  ) async {
    await pumpCard(tester, paper(0));

    expect(find.text('Paper 0'), findsOneWidget);
    expect(find.text('6h ago'), findsOneWidget);
    // The mockup's card: no authors, no source.
    expect(find.textContaining('Ada Lovelace'), findsNothing);
    expect(find.textContaining('arXiv'), findsNothing);
  });

  testWidgets('says Code available when the code is published', (tester) async {
    await pumpCard(tester, with_({'has_code': true}));
    expect(find.text('6h ago · Code available'), findsOneWidget);

    await pumpCard(tester, with_({'has_code': false}));
    expect(find.text('6h ago'), findsOneWidget);
  });

  testWidgets('without a publication date, counts from when Butine read it', (
    tester,
  ) async {
    await pumpCard(
      tester,
      with_({'published_at': null, 'fetched_at': '2026-11-10T04:00:00Z'}),
    );
    expect(find.text('2h ago'), findsOneWidget);
  });

  testWidgets('a tap opens it', (tester) async {
    var taps = 0;
    await pumpCard(tester, paper(0), onTap: () => taps++);

    await tester.tap(find.text('Paper 0'));
    expect(taps, 1);
  });

  testWidgets('a card shows the headline instead of the title', (tester) async {
    await pumpCard(tester, paperWith(headline: 'Runs an LLM on an FPGA'));

    expect(find.text('Runs an LLM on an FPGA'), findsOneWidget);
    expect(find.text('Paper 0'), findsNothing);
  });

  testWidgets('without a headline yet, a card shows the original title', (
    tester,
  ) async {
    await pumpCard(tester, paperWith());

    expect(find.text('Paper 0'), findsOneWidget);
  });

  testWidgets('the kicker reads affiliation · category', (tester) async {
    await pumpCard(tester, paperWith(affiliation: 'ETH Zürich'));

    expect(find.text('ETH ZÜRICH · CS.LG'), findsOneWidget);
  });

  testWidgets('without an affiliation, the kicker reads the category alone', (
    tester,
  ) async {
    await pumpCard(tester, paperWith());

    expect(find.text('CS.LG'), findsOneWidget);
  });

  testWidgets('without affiliation nor category, there is no kicker', (
    tester,
  ) async {
    await pumpCard(tester, paperWith(primaryCategory: ''));

    expect(find.byType(Kicker), findsNothing);
  });
}
