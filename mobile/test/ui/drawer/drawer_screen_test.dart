import 'package:butine/data/api/butine_api.dart';
import 'package:butine/ui/core/theme.dart';
import 'package:butine/ui/drawer/drawer_screen.dart';
import 'package:butine/ui/drawer/drawer_view_model.dart';
import 'package:butine/ui/core/components.dart';
import 'package:butine/ui/feed/paper_card.dart';
import 'package:butine/ui/paper/key_figures.dart';
import 'package:butine/ui/paper/paper_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../feed/feed_test.dart' show FakeFeedRepository, drawer, served;
import 'new_drawer_test.dart' show FakeDrawerRepository;

void main() {
  /// What the drawer screen popped with.
  Object? popped;

  /// The drawer screen pushed over a home page, to see it pop.
  Future<void> pumpDrawer(
    WidgetTester tester,
    FakeDrawerRepository repo, {
    FakeFeedRepository? feed,
    DrawerStatus status = DrawerStatus.ready,
    ThemeData? theme,
  }) async {
    feed ??= FakeFeedRepository(5);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              popped = await Navigator.of(context).push(
                MaterialPageRoute<bool>(
                  builder: (_) => DrawerScreen(
                    viewModel: DrawerViewModel(repo, feed!, drawer(status)),
                  ),
                ),
              );
            },
            child: const Text('home'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
  }

  testWidgets('Latest papers shows the drawer\'s three latest matches', (
    tester,
  ) async {
    final feed = FakeFeedRepository(5);
    await pumpDrawer(tester, FakeDrawerRepository(), feed: feed);

    expect(find.text('LATEST PAPERS'), findsOneWidget);
    expect(find.byType(PaperCard), findsNWidgets(3));
    for (final title in ['Paper 0', 'Paper 1', 'Paper 2']) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.text('Paper 3'), findsNothing);
    expect(feed.drawerIds, [1]);
  });

  testWidgets('an older lead pick does not push out newer matches', (
    tester,
  ) async {
    /// paper(i) published [day] days into November, or only fetched then.
    FeedPaperOut on(
      int i,
      int day, {
      bool lead = false,
      bool fetched = false,
    }) => FeedPaperOut.fromJson({
      ...served(i, lead: lead).toJson(),
      'published_at': fetched ? null : '2026-11-${day}T00:00:00Z',
      'fetched_at': '2026-11-${day}T06:00:00Z',
    });
    // The server puts the lead first, then the newest.
    final feed = FakeFeedRepository(0)
      ..served = [
        on(0, 10, lead: true),
        on(1, 14),
        on(2, 13, fetched: true),
        on(3, 12),
        on(4, 11),
      ];
    await pumpDrawer(tester, FakeDrawerRepository(), feed: feed);

    expect(
      tester
          .widgetList<PaperCard>(find.byType(PaperCard))
          .map((c) => c.paper.externalId),
      ['p1', 'p2', 'p3'],
    );
  });

  testWidgets('a top pick is a small card here, as in the mockup', (
    tester,
  ) async {
    final feed = FakeFeedRepository(0)..served = [served(0, lead: true)];
    await pumpDrawer(tester, FakeDrawerRepository(), feed: feed);

    expect(find.text('Headline 0'), findsOneWidget);
    expect(find.text('Paper 0'), findsNothing); // no original title
    expect(find.byType(KeyFigures), findsNothing);
  });

  testWidgets('a ready drawer shows its name, state and prompt', (
    tester,
  ) async {
    await pumpDrawer(tester, FakeDrawerRepository());
    expect(find.text('Batteries'), findsOneWidget);
    expect(find.text('Ready'), findsOneWidget);
    expect(find.text('PROMPT'), findsOneWidget);
    expect(find.text('Prompt of Batteries'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Its papers leave your feed.'),
      100,
    );
    expect(find.text('Delete drawer'), findsOneWidget);
  });

  testWidgets('a card opens its paper', (tester) async {
    await pumpDrawer(tester, FakeDrawerRepository());
    await tester.tap(find.text('Paper 1'));
    await tester.pumpAndSettle();
    expect(find.byType(PaperScreen), findsOneWidget);
  });

  testWidgets('Back returns without deleting', (tester) async {
    popped = null;
    await pumpDrawer(tester, FakeDrawerRepository());
    await tester.tap(find.byType(RoundIconButton));
    await tester.pumpAndSettle();
    expect(find.byType(DrawerScreen), findsNothing);
    expect(popped, isNull);
  });

  testWidgets('a pending drawer says Butine is reading, and waits for papers', (
    tester,
  ) async {
    final feed = FakeFeedRepository(5);
    await pumpDrawer(
      tester,
      FakeDrawerRepository(),
      feed: feed,
      status: DrawerStatus.pending,
    );
    expect(find.text('Butine is reading the latest papers…'), findsOneWidget);
    expect(find.text('LATEST PAPERS'), findsOneWidget);
    expect(
      find.text('The first papers appear here in a few minutes.'),
      findsOneWidget,
    );
    expect(find.byType(PaperCard), findsNothing);
    expect(feed.drawerIds, isEmpty);
  });

  testWidgets('a frozen drawer says so, with no Latest papers', (tester) async {
    final feed = FakeFeedRepository(5);
    await pumpDrawer(
      tester,
      FakeDrawerRepository(),
      feed: feed,
      status: DrawerStatus.frozen,
    );
    expect(find.text('Frozen'), findsOneWidget);
    expect(
      find.text('This drawer is frozen. Your plan includes fewer drawers.'),
      findsOneWidget,
    );
    expect(find.text('LATEST PAPERS'), findsNothing);
    expect(find.byType(PaperCard), findsNothing);
    expect(feed.drawerIds, isEmpty);
    expect(find.text('Delete drawer'), findsOneWidget);
    expect(find.text('Its papers leave your feed.'), findsNothing);
  });

  testWidgets('a ready drawer with no match yet says so', (tester) async {
    await pumpDrawer(
      tester,
      FakeDrawerRepository(),
      feed: FakeFeedRepository(0),
    );
    expect(find.text('No paper matched this drawer yet.'), findsOneWidget);
  });

  testWidgets('Latest papers that fail to load offer Retry', (tester) async {
    final feed = FakeFeedRepository(5)..failure = http.ClientException('down');
    await pumpDrawer(tester, FakeDrawerRepository(), feed: feed);
    expect(find.textContaining('Could not reach Butine'), findsOneWidget);
    expect(find.byType(PaperCard), findsNothing);

    feed.failure = null;
    await tester.tap(find.widgetWithText(ButineButton, 'Retry'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not reach Butine'), findsNothing);
    expect(find.byType(PaperCard), findsNWidgets(3));
  });

  final sheet = find.byType(ButineSheet);
  final confirm = find.descendant(
    of: sheet,
    matching: find.widgetWithText(ButineButton, 'Delete'),
  );

  Future<void> askToDelete(WidgetTester tester) async {
    await tester.scrollUntilVisible(find.text('Delete drawer'), 100);
    await tester.tap(find.text('Delete drawer'));
    await tester.pumpAndSettle();
  }

  testWidgets('Delete drawer asks in a sheet; Cancel keeps the drawer', (
    tester,
  ) async {
    final repo = FakeDrawerRepository();
    await pumpDrawer(tester, repo);

    await askToDelete(tester);
    expect(sheet, findsOneWidget);
    expect(find.text('Delete “Batteries”?'), findsOneWidget);
    expect(
      find.descendant(
        of: sheet,
        matching: find.text('Its papers leave your feed.'),
      ),
      findsOneWidget,
    );
    expect(confirm, findsOneWidget);

    await tester.tap(find.widgetWithText(ButineButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(find.byType(DrawerScreen), findsOneWidget);
    expect(repo.deleted, isEmpty);
  });

  testWidgets('confirming deletes and goes back', (tester) async {
    popped = null;
    final repo = FakeDrawerRepository();
    await pumpDrawer(tester, repo);

    await askToDelete(tester);
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(repo.deleted, [1]);
    expect(find.byType(DrawerScreen), findsNothing);
    expect(popped, isTrue);
  });

  testWidgets('a failed delete says so in the sheet; Retry deletes', (
    tester,
  ) async {
    final repo = FakeDrawerRepository(failure: http.ClientException('down'));
    await pumpDrawer(tester, repo);

    await askToDelete(tester);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: sheet,
        matching: find.textContaining('Could not reach Butine'),
      ),
      findsOneWidget,
    );
    expect(confirm, findsNothing);
    expect(find.byType(DrawerScreen), findsOneWidget);

    repo.failure = null;
    await tester.tap(
      find.descendant(
        of: sheet,
        matching: find.widgetWithText(ButineButton, 'Retry'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.deleted, [1]);
    expect(find.byType(DrawerScreen), findsNothing);
    expect(popped, isTrue);
  });

  testWidgets('a failed delete is forgotten when asked again', (tester) async {
    final repo = FakeDrawerRepository(failure: http.ClientException('down'));
    await pumpDrawer(tester, repo);
    await askToDelete(tester);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ButineButton, 'Cancel'));
    await tester.pumpAndSettle();

    await askToDelete(tester);
    expect(find.textContaining('Could not reach Butine'), findsNothing);
    expect(confirm, findsOneWidget);
  });

  for (final (name, theme) in [('light', lightTheme), ('dark', darkTheme)]) {
    for (final status in DrawerStatus.values) {
      testWidgets('a ${status.name} drawer is readable in the $name theme', (
        tester,
      ) async {
        await pumpDrawer(
          tester,
          FakeDrawerRepository(),
          status: status,
          theme: theme,
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      });
    }

    testWidgets('the delete sheet is readable in the $name theme', (
      tester,
    ) async {
      await pumpDrawer(tester, FakeDrawerRepository(), theme: theme);
      await askToDelete(tester);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    });
  }
}
