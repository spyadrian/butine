import 'package:butine/data/api/butine_api.dart';
import 'package:butine/ui/core/components.dart';
import 'package:butine/ui/core/theme.dart';
import 'package:butine/ui/feed/paper_card.dart';
import 'package:butine/ui/paper/key_figures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'feed_test.dart' show drawer, paper;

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

/// A top pick with a headline, as the worker leaves it once read in full.
FeedPaperOut topPick({
  List<Map<String, String>> keyFigures = const [
    {'value': '4×', 'label': 'less memory'},
    {'value': '−0.2%', 'label': 'accuracy'},
  ],
  bool? hasCode,
  bool lead = false,
  int i = 0,
}) => FeedPaperOut.fromJson({
  ...paper(i).toJson(),
  'headline': 'Runs an LLM on an FPGA',
  'top_pick': true,
  'lead': lead,
  'key_figures': keyFigures,
  'has_code': hasCode,
});

void main() {
  // paper() was published at midnight UTC on Nov 10.
  final now = DateTime.utc(2026, 11, 10, 6);

  Future<void> pumpCard(
    WidgetTester tester,
    FeedPaperOut p, {
    VoidCallback? onTap,
    List<DrawerOut> drawers = const [],
    ThemeData? theme,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: theme ?? lightTheme,
      home: Scaffold(
        body: PaperCard(paper: p, now: now, onTap: onTap, drawers: drawers),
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

  group('a top pick is a big card', () {
    testWidgets('with its key figures, original title, authors and drawer', (
      tester,
    ) async {
      await pumpCard(tester, topPick(), drawers: [drawer(DrawerStatus.ready)]);

      expect(find.text('Runs an LLM on an FPGA'), findsOneWidget);
      expect(find.text('4×'), findsOneWidget);
      expect(find.text('less memory'), findsOneWidget);
      expect(find.text('−0.2%'), findsOneWidget);
      expect(find.text('accuracy'), findsOneWidget);
      expect(find.text('Paper 0'), findsOneWidget);
      expect(find.text('6h ago · Lovelace, Turing'), findsOneWidget);
      expect(find.text('Batteries'), findsOneWidget);
    });

    testWidgets('without key figures, it has no block of figures', (
      tester,
    ) async {
      await pumpCard(tester, topPick(keyFigures: const []));

      expect(find.byType(KeyFigures), findsNothing);
      expect(find.text('Paper 0'), findsOneWidget);
    });

    testWidgets('says Code available only when the code is published', (
      tester,
    ) async {
      await pumpCard(tester, topPick(hasCode: true));
      expect(
        find.text('6h ago · Code available · Lovelace, Turing'),
        findsOneWidget,
      );

      await pumpCard(tester, topPick(hasCode: false));
      expect(find.textContaining('Code available'), findsNothing);

      await pumpCard(tester, topPick());
      expect(find.textContaining('Code available'), findsNothing);
    });

    testWidgets('a match that is not a top pick has none of it', (
      tester,
    ) async {
      await pumpCard(
        tester,
        FeedPaperOut.fromJson({
          ...topPick().toJson(),
          'top_pick': false,
          'key_figures': <Object>[],
        }),
        drawers: [drawer(DrawerStatus.ready)],
      );

      expect(find.text('Paper 0'), findsNothing);
      expect(find.textContaining('Lovelace'), findsNothing);
      expect(find.text('Batteries'), findsNothing);
    });

    for (final (name, theme) in [('light', lightTheme), ('dark', darkTheme)]) {
      testWidgets('readable in the $name theme', (tester) async {
        await pumpCard(
          tester,
          topPick(hasCode: true),
          drawers: [drawer(DrawerStatus.ready)],
          theme: theme,
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      });
    }
  });
}
