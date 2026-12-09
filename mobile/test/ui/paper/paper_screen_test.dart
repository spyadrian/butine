import 'package:butine/data/api/butine_api.dart';
import 'package:butine/ui/core/components.dart';
import 'package:butine/ui/core/theme.dart';
import 'package:butine/ui/feed/paper_card.dart';
import 'package:butine/ui/paper/key_figures.dart';
import 'package:butine/ui/paper/paper_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../feed/feed_test.dart'
    show FakeFeedRepository, drawer, paper, pumpFeed;
import '../feed/paper_card_test.dart' show paperWith, topPick;

const longAbstract =
    'Running large language models on edge devices is limited less by '
    'compute than by the bandwidth needed to stream weights.';

FeedPaperOut withAbstract(String abstract) =>
    FeedPaperOut.fromJson({...paper(0).toJson(), 'abstract': abstract});

void main() {
  /// Opens the paper on top of a home screen, so Back has somewhere to go.
  Future<List<Uri>> pumpPaper(
    WidgetTester tester,
    FeedPaperOut p, {
    ThemeData? theme,
  }) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PaperScreen(
                    paper: p,
                    drawers: [
                      drawer(DrawerStatus.ready),
                      drawer(DrawerStatus.ready, id: 2, name: 'Solar'),
                    ],
                    openLink: (uri) async {
                      opened.add(uri);
                      return true;
                    },
                  ),
                ),
              ),
              child: const Text('Home'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    return opened;
  }

  Finder round(String label) => find.byWidgetPredicate(
    (w) => w is RoundIconButton && w.semanticLabel == label,
  );

  testWidgets('Back returns to the previous screen', (tester) async {
    await pumpPaper(tester, paper(0));

    await tester.tap(round('Back'));
    await tester.pumpAndSettle();

    expect(find.byType(PaperScreen), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('Save and Share are shown, announced disabled, and do nothing', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpPaper(tester, paper(0));

    for (final label in ['Save', 'Share']) {
      expect(
        tester.getSemantics(round(label)),
        isSemantics(
          label: label,
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
        ),
      );
      await tester.tap(round(label));
      await tester.pumpAndSettle();
      expect(find.byType(PaperScreen), findsOneWidget);
    }
    semantics.dispose();
  });

  testWidgets('shows title, every author, source and date, drawers, abstract', (
    tester,
  ) async {
    await pumpPaper(tester, withAbstract(longAbstract));

    expect(find.text('Paper 0'), findsOneWidget);
    expect(find.text('Ada Lovelace, Alan Turing'), findsOneWidget);
    expect(
      find.text('arXiv — Computer Science · Nov 10, 2026'),
      findsOneWidget,
    );
    expect(find.text('Batteries'), findsOneWidget);
    expect(find.text('Solar'), findsOneWidget);
    expect(find.text('ABSTRACT'), findsOneWidget);
    expect(find.text(longAbstract), findsOneWidget);
  });

  testWidgets('the headline in large, the original title under it', (
    tester,
  ) async {
    await pumpPaper(tester, paperWith(headline: 'Runs an LLM on an FPGA'));

    final headline = tester.getRect(find.text('Runs an LLM on an FPGA'));
    final title = tester.getRect(find.text('Paper 0'));
    expect(title.top, greaterThan(headline.bottom));
    TextStyle style(String t) => tester.widget<Text>(find.text(t)).style!;
    expect(
      style('Runs an LLM on an FPGA').fontSize!,
      greaterThan(style('Paper 0').fontSize!),
    );
  });

  testWidgets('without a headline, the title alone, in large', (tester) async {
    await pumpPaper(tester, paperWith());

    expect(find.text('Paper 0'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Paper 0')).style!.fontSize, 28);
  });

  testWidgets('the kicker sits above the headline', (tester) async {
    await pumpPaper(
      tester,
      paperWith(headline: 'Runs an LLM on an FPGA', affiliation: 'ETH Zürich'),
    );

    final kicker = tester.getRect(find.text('ETH ZÜRICH · CS.LG'));
    final headline = tester.getRect(find.text('Runs an LLM on an FPGA'));
    expect(kicker.bottom, lessThanOrEqualTo(headline.top));
  });

  testWidgets('without affiliation nor category, there is no kicker', (
    tester,
  ) async {
    await pumpPaper(tester, paperWith(primaryCategory: ''));

    expect(find.byType(Kicker), findsNothing);
  });

  testWidgets('the title and abstract are set in Literata', (tester) async {
    await pumpPaper(tester, withAbstract(longAbstract));

    for (final text in ['Paper 0', longAbstract]) {
      final style = tester.widget<Text>(find.text(text)).style!;
      expect(style.fontFamily, paperFontFamily);
    }
  });

  testWidgets('Read on arXiv stays at the bottom and opens the paper', (
    tester,
  ) async {
    final opened = await pumpPaper(
      tester,
      withAbstract(List.filled(30, longAbstract).join(' ')),
    );
    final button = tester.getRect(find.text('Read on arXiv'));

    await tester.drag(find.text('Paper 0'), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.text('Paper 0').hitTestable(), findsNothing);
    expect(tester.getRect(find.text('Read on arXiv')), button);

    await tester.tap(find.text('Read on arXiv'));
    expect(opened, [Uri.parse('https://arxiv.org/abs/p0')]);
  });

  testWidgets('a top pick shows its key figures under the original title', (
    tester,
  ) async {
    await pumpPaper(tester, topPick());

    expect(find.text('4×'), findsOneWidget);
    expect(find.text('less memory'), findsOneWidget);
    expect(find.text('−0.2%'), findsOneWidget);
    expect(find.text('accuracy'), findsOneWidget);
    final title = tester.getRect(find.text('Paper 0'));
    final figures = tester.getRect(find.byType(KeyFigures));
    expect(figures.top, greaterThan(title.bottom));
  });

  testWidgets('another match has no block of key figures', (tester) async {
    await pumpPaper(
      tester,
      FeedPaperOut.fromJson({...topPick().toJson(), 'top_pick': false}),
    );

    expect(find.byType(KeyFigures), findsNothing);
    expect(find.text('4×'), findsNothing);
  });

  testWidgets('a top pick without key figures has no block of them', (
    tester,
  ) async {
    await pumpPaper(tester, topPick(keyFigures: const []));

    expect(find.byType(KeyFigures), findsNothing);
  });

  for (final (name, theme) in [('light', lightTheme), ('dark', darkTheme)]) {
    testWidgets('readable in the $name theme', (tester) async {
      await pumpPaper(tester, paper(0), theme: theme);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });

    testWidgets('a top pick is readable in the $name theme', (tester) async {
      await pumpPaper(tester, topPick(), theme: theme);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });
  }

  testWidgets('tapping a card opens its paper without a network call', (
    tester,
  ) async {
    final feed = FakeFeedRepository(1);
    await pumpFeed(tester, feed);
    final calls = feed.offsets.length;

    await tester.tap(find.byType(PaperCard));
    await tester.pumpAndSettle();

    expect(find.byType(PaperScreen), findsOneWidget);
    expect(find.text('Read on arXiv'), findsOneWidget);
    expect(feed.offsets.length, calls);
  });
}
