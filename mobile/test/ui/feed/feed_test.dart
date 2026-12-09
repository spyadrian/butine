import 'dart:async';

import 'package:butine/data/api/butine_api.dart';
import 'package:butine/data/repositories/feed_repository.dart';
import 'package:butine/ui/drawer/drawer_screen.dart';
import 'package:butine/ui/drawer/drawer_view_model.dart';
import 'package:butine/ui/core/components.dart';
import 'package:butine/ui/feed/feed_screen.dart';
import 'package:butine/ui/feed/feed_view_model.dart';
import 'package:butine/ui/feed/paper_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../../data/repositories/user_repository_test.dart' show FakeDeviceStore;
import '../drawer/new_drawer_test.dart' show FakeDrawerRepository;

FeedPaperOut paper(int i) => FeedPaperOut(
  externalId: 'p$i',
  title: 'Paper $i',
  authors: const ['Ada Lovelace', 'Alan Turing'],
  abstract2: 'Abstract',
  categories: const ['cs.LG'],
  primaryCategory: 'cs.LG',
  affiliation: FeedPaperOutAffiliation.fromJson(null),
  link: 'https://arxiv.org/abs/p$i',
  publishedAt: FeedPaperOutPublishedAt.fromJson('2026-11-10T00:00:00Z'),
  fetchedAt: DateTime.utc(2026, 11, 10, 6),
  source: 'arXiv — Computer Science',
  headline: FeedPaperOutHeadline.fromJson(null),
  score: 0.8,
  drawerIds: const [1],
  topPick: false,
  lead: false,
  keyFigures: const [],
  hasCode: FeedPaperOutHasCode.fromJson(null),
);

/// Serves [total] papers, newest first, in pages; throws [failure] if set.
class FakeFeedRepository implements FeedRepository {
  FakeFeedRepository(this.total);

  int total;
  Object? failure;

  /// Papers that arrived on top since the first page.
  int shift = 0;
  final offsets = <int>[];

  /// The time each page was read as of.
  final asOfs = <DateTime>[];

  /// The drawer asked for with each page; null is All.
  final drawerIds = <int?>[];

  /// When set, pages wait for it: lets a test see the loading state.
  Completer<void>? gate;

  @override
  Future<List<FeedPaperOut>> page({
    required int offset,
    required DateTime asOf,
    int? drawerId,
  }) async {
    offsets.add(offset);
    asOfs.add(asOf);
    drawerIds.add(drawerId);
    await gate?.future;
    if (failure != null) throw failure!;
    final end = (offset + feedPageSize).clamp(0, total + shift);
    return [for (var i = offset; i < end; i++) paper(i - shift)];
  }
}

/// The honey dot, labelled for screen readers.
final newDot = find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.label == 'New',
);

DrawerOut drawer(
  DrawerStatus status, {
  int id = 1,
  String name = 'Batteries',
}) => DrawerOut(
  id: id,
  name: name,
  icon: 'bolt',
  prompt: 'Prompt of $name',
  createdAt: DateTime.utc(2026, 11, 11),
  status: status,
);

final threeDrawers = [
  drawer(DrawerStatus.ready),
  drawer(DrawerStatus.ready, id: 2, name: 'Solar'),
  drawer(DrawerStatus.pending, id: 3, name: 'Robots'),
];

Future<FeedViewModel> pumpFeed(
  WidgetTester tester,
  FeedRepository feed, {
  DateTime Function()? now,
  DrawerStatus status = DrawerStatus.ready,
  List<DrawerOut>? drawers,
  FakeDeviceStore? store,
  FakeDrawerRepository? repo,
}) async {
  repo ??= FakeDrawerRepository(drawers: drawers ?? [drawer(status)]);
  final vm = FeedViewModel(
    feed,
    repo,
    store ?? FakeDeviceStore(),
    now: now ?? DateTime.now,
  );
  await tester.pumpWidget(
    MaterialApp(
      home: FeedScreen(viewModel: vm),
      routes: {
        '/settings': (_) => const Text('Settings screen'),
        '/new-drawer': (_) => const Text('New drawer screen'),
        '/drawer': (context) => DrawerScreen(
          viewModel: DrawerViewModel(
            repo!,
            ModalRoute.of(context)!.settings.arguments! as DrawerOut,
          ),
        ),
      },
    ),
  );
  await tester.pumpAndSettle();
  return vm;
}

void main() {
  group('view model', () {
    FeedViewModel vmFor(FeedRepository feed) => FeedViewModel(
      feed,
      FakeDrawerRepository(drawers: [drawer(DrawerStatus.ready)]),
      FakeDeviceStore(),
    );

    test('pages by 50 with no duplicate or gap, then stops', () async {
      final feed = FakeFeedRepository(120);
      final vm = vmFor(feed);

      await vm.refresh();
      await vm.loadMore();
      await vm.loadMore();
      await vm.loadMore(); // past the end: no call

      expect(feed.offsets, [0, 50, 100]);
      expect(vm.papers.map((p) => p.externalId), [
        for (var i = 0; i < 120; i++) 'p$i',
      ]);
      expect(vm.done, isTrue);
    });

    test('a paper pushed down by a new arrival is not shown twice', () async {
      final feed = FakeFeedRepository(60);
      final vm = vmFor(feed);
      await vm.refresh();

      feed.shift = 1; // a new paper on top: p49 comes back at offset 50
      await vm.loadMore();

      expect(vm.papers.map((p) => p.externalId), [
        for (var i = 0; i < 60; i++) 'p$i',
      ]);
    });

    test(
      'the pages of one read share its time, a refresh takes a new one',
      () async {
        final feed = FakeFeedRepository(120);
        var clock = DateTime.utc(2026, 11, 10, 7);
        final vm = FeedViewModel(
          feed,
          FakeDrawerRepository(drawers: [drawer(DrawerStatus.ready)]),
          FakeDeviceStore(),
          now: () => clock,
        );

        await vm.refresh();
        clock = clock.add(const Duration(hours: 2));
        await vm.loadMore();
        await vm.refresh();

        expect(feed.asOfs, [
          DateTime.utc(2026, 11, 10, 7),
          DateTime.utc(2026, 11, 10, 7),
          DateTime.utc(2026, 11, 10, 9),
        ]);
      },
    );

    test('refresh starts again from the top', () async {
      final feed = FakeFeedRepository(120);
      final vm = vmFor(feed);
      await vm.refresh();
      await vm.loadMore();

      feed.total = 3;
      await vm.refresh();

      expect(feed.offsets.last, 0);
      expect(vm.papers, hasLength(3));
      expect(vm.done, isTrue);
    });

    test('an error is kept, and a retry clears it', () async {
      final feed = FakeFeedRepository(3)
        ..failure = http.ClientException('offline');
      final vm = vmFor(feed);

      await vm.refresh();
      expect(vm.error, isNotNull);

      feed.failure = null;
      await vm.refresh();
      expect(vm.error, isNull);
      expect(vm.papers, hasLength(3));
    });
  });

  group('drawers', () {
    test('selecting a drawer loads its feed, All goes back', () async {
      final feed = FakeFeedRepository(3);
      final vm = FeedViewModel(
        feed,
        FakeDrawerRepository(drawers: threeDrawers),
        FakeDeviceStore(),
      );
      await vm.refresh();

      await vm.select(2);
      expect(vm.selected?.name, 'Solar');
      expect(feed.drawerIds.last, 2);

      await vm.select(null);
      expect(vm.selected, isNull);
      expect(feed.drawerIds.last, isNull);
    });

    test('a selection made while a page loads wins', () async {
      final feed = FakeFeedRepository(3)..gate = Completer();
      final vm = FeedViewModel(
        feed,
        FakeDrawerRepository(drawers: threeDrawers),
        FakeDeviceStore(),
      );
      final first = vm.refresh();
      final second = vm.select(2);
      feed.gate!.complete();
      await (first, second).wait;

      expect(feed.drawerIds, [null, 2]);
      expect(vm.loading, isFalse);
      expect(vm.papers, hasLength(3));
    });

    test('reading follows the selected drawer', () async {
      final vm = FeedViewModel(
        FakeFeedRepository(0),
        FakeDrawerRepository(drawers: threeDrawers),
        FakeDeviceStore(),
      );
      await vm.refresh();
      expect(vm.reading, isTrue); // Robots is pending

      await vm.select(2);
      expect(vm.reading, isFalse);
    });
  });

  group('pending', () {
    const poll = Duration(seconds: 10);

    testWidgets('papers come in once the drawer is ready, without a pull', (
      tester,
    ) async {
      final feed = FakeFeedRepository(0);
      final repo = FakeDrawerRepository(
        drawers: [drawer(DrawerStatus.pending)],
      );
      await pumpFeed(tester, feed, repo: repo);
      expect(find.text('Butine is reading the latest papers…'), findsOneWidget);

      await tester.pump(poll); // still pending: the feed is not asked again
      expect(feed.offsets, [0]);

      repo.drawers = [drawer(DrawerStatus.ready)];
      feed.total = 2;
      await tester.pump(poll);
      await tester.pumpAndSettle();
      expect(feed.offsets, [0, 0]);
      expect(find.byType(PaperCard), findsNWidgets(2));

      await tester.pump(poll * 6); // nothing pending: no more checks
      expect(feed.offsets, [0, 0]);
    });

    testWidgets('a failed check tries again later', (tester) async {
      final feed = FakeFeedRepository(0);
      final repo = FakeDrawerRepository(
        drawers: [drawer(DrawerStatus.pending)],
      );
      await pumpFeed(tester, feed, repo: repo);

      repo.failure = http.ClientException('offline');
      await tester.pump(poll);
      expect(find.textContaining('Could not reach Butine'), findsNothing);

      repo
        ..failure = null
        ..drawers = [drawer(DrawerStatus.ready)];
      feed.total = 1;
      await tester.pump(poll);
      await tester.pumpAndSettle();
      expect(find.byType(PaperCard), findsOneWidget);
    });

    testWidgets('leaving the feed stops the checks', (tester) async {
      await pumpFeed(
        tester,
        FakeFeedRepository(0),
        status: DrawerStatus.pending,
      );
      await tester.pumpWidget(const SizedBox());
      // The test fails if a timer outlives the screen.
    });
  });

  group('New', () {
    final opened = DateTime.utc(2026, 11, 11, 8);

    FeedViewModel vmWith(FakeDeviceStore store) => FeedViewModel(
      FakeFeedRepository(3),
      FakeDrawerRepository(drawers: [drawer(DrawerStatus.ready)]),
      store,
      now: () => opened,
    );

    test('first open: nothing is New, and the open is kept', () async {
      final store = FakeDeviceStore();
      final vm = vmWith(store);
      await vm.open();

      expect(vm.papers.where(vm.isNew), isEmpty);
      expect(store.feedOpenedAt, opened);
    });

    test(
      'papers fetched since the last open are New, older ones not',
      () async {
        // Papers are fetched at 06:00 on Nov 10.
        final before = vmWith(
          FakeDeviceStore()..feedOpenedAt = DateTime.utc(2026, 11, 10, 5),
        );
        await before.open();
        expect(before.papers.every(before.isNew), isTrue);

        final after = vmWith(
          FakeDeviceStore()..feedOpenedAt = DateTime.utc(2026, 11, 10, 7),
        );
        await after.open();
        expect(after.papers.where(after.isNew), isEmpty);
      },
    );

    test('a refresh keeps the signal and the date', () async {
      final store = FakeDeviceStore()
        ..feedOpenedAt = DateTime.utc(2026, 11, 10, 5);
      final vm = vmWith(store);
      await vm.open();
      await vm.refresh();
      await vm.select(null);

      expect(store.feedOpenSaves, 1);
      expect(vm.papers.every(vm.isNew), isTrue);
    });

    testWidgets('a New paper carries the honey dot, others do not', (
      tester,
    ) async {
      await pumpFeed(
        tester,
        FakeFeedRepository(1),
        store: FakeDeviceStore()..feedOpenedAt = DateTime.utc(2026, 11, 10, 5),
      );
      expect(newDot, findsOneWidget);
      expect(find.text('New'), findsNothing); // never as text
    });

    testWidgets('no dot on the first open', (tester) async {
      await pumpFeed(tester, FakeFeedRepository(1));
      expect(newDot, findsNothing);
    });
  });

  group('header', () {
    testWidgets('shows the date, All and the avatar', (tester) async {
      await pumpFeed(
        tester,
        FakeFeedRepository(1),
        drawers: threeDrawers,
        now: () => DateTime(2026, 12, 8, 9),
      );

      expect(find.text('Tuesday, December 8'), findsOneWidget);
      expect(find.widgetWithText(Pill, 'All'), findsOneWidget);
      expect(find.text('All'), findsNWidgets(2)); // the title and its pill
      expect(find.bySemanticsLabel('Settings'), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
    });

    testWidgets('a pill names the view, All names it back', (tester) async {
      await pumpFeed(tester, FakeFeedRepository(1), drawers: threeDrawers);

      await tester.tap(find.widgetWithText(Pill, 'Solar'));
      await tester.pumpAndSettle();
      expect(find.text('Solar'), findsNWidgets(2)); // the title and its pill
      expect(find.text('All'), findsOneWidget); // its pill only
      expect(
        tester.getSemantics(find.widgetWithText(Pill, 'Solar')),
        isSemantics(label: 'Solar', isSelected: true),
      );

      await tester.tap(find.widgetWithText(Pill, 'All'));
      await tester.pumpAndSettle();
      expect(find.text('Solar'), findsOneWidget);
      expect(find.text('All'), findsNWidgets(2));
    });

    testWidgets('the chosen pill is brought into view', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final many = [
        for (var i = 1; i <= 8; i++)
          drawer(DrawerStatus.ready, id: i, name: 'Drawer number $i'),
      ];
      final vm = await pumpFeed(tester, FakeFeedRepository(1), drawers: many);
      final last = find.widgetWithText(Pill, 'Drawer number 8');
      expect(tester.getRect(last).right, greaterThan(360));

      await vm.select(8);
      await tester.pumpAndSettle();
      expect(tester.getRect(last).left, greaterThanOrEqualTo(0));
      expect(tester.getRect(last).right, lessThanOrEqualTo(360));
    });

    testWidgets('the avatar opens the Settings', (tester) async {
      await pumpFeed(tester, FakeFeedRepository(1));

      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Settings screen'), findsOneWidget);
    });
  });

  group('nav bar', () {
    testWidgets('the feed tab is on, the others are shown disabled', (
      tester,
    ) async {
      await pumpFeed(tester, FakeFeedRepository(1));

      expect(
        tester.getSemantics(find.bySemanticsLabel('Today')),
        isSemantics(label: 'Today', isButton: true, isSelected: true),
      );
      for (final tab in ['Categories', 'Saved', 'Search']) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(tab)),
          isSemantics(
            label: tab,
            isButton: true,
            hasEnabledState: true,
            isEnabled: false,
          ),
          reason: tab,
        );
      }
    });

    testWidgets('Categories, Saved and Search go nowhere', (tester) async {
      await pumpFeed(tester, FakeFeedRepository(1));

      for (final tab in ['Categories', 'Saved', 'Search', 'Today']) {
        await tester.tap(find.bySemanticsLabel(tab));
        await tester.pumpAndSettle();
        expect(find.byType(FeedScreen), findsOneWidget, reason: tab);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('only on the feed', (tester) async {
      await pumpFeed(tester, FakeFeedRepository(1));
      expect(find.bySemanticsLabel('Saved'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Saved'), findsNothing);
    });
  });

  group('pills', () {
    testWidgets('with a single drawer, only + is left', (tester) async {
      await pumpFeed(tester, FakeFeedRepository(1));
      expect(find.byType(Pill), findsNothing);

      await tester.tap(find.bySemanticsLabel('New drawer'));
      await tester.pumpAndSettle();
      expect(find.text('New drawer screen'), findsOneWidget);
    });

    testWidgets('All, one pill per drawer in order, then +', (tester) async {
      await pumpFeed(tester, FakeFeedRepository(1), drawers: threeDrawers);

      final labels = tester
          .widgetList<Pill>(find.byType(Pill))
          .map((p) => p.label);
      expect(labels, ['All', 'Batteries', 'Solar', 'Robots']);
      expect(find.text('3 drawers'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('New drawer'));
      await tester.pumpAndSettle();
      expect(find.text('New drawer screen'), findsOneWidget);
    });

    testWidgets('a pill filters the feed and shows its prompt', (tester) async {
      final feed = FakeFeedRepository(2);
      await pumpFeed(tester, feed, drawers: threeDrawers);

      await tester.tap(find.widgetWithText(Pill, 'Solar'));
      await tester.pumpAndSettle();
      expect(feed.drawerIds.last, 2);
      expect(find.text('Prompt of Solar'), findsOneWidget);
      expect(find.text('3 drawers'), findsNothing);

      await tester.tap(find.widgetWithText(Pill, 'All'));
      await tester.pumpAndSettle();
      expect(feed.drawerIds.last, isNull);
      expect(find.text('3 drawers'), findsOneWidget);
    });

    testWidgets(
      'a long press opens the drawer; Delete removes it, back to All',
      (tester) async {
        final feed = FakeFeedRepository(3);
        await pumpFeed(tester, feed, drawers: threeDrawers);
        await tester.tap(find.widgetWithText(Pill, 'Solar'));
        await tester.pumpAndSettle();

        await tester.longPress(find.widgetWithText(Pill, 'Solar'));
        await tester.pumpAndSettle();
        expect(find.text('Prompt of Solar'), findsOneWidget);

        await tester.tap(find.widgetWithText(OutlinedButton, 'Delete'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(find.byType(FeedScreen), findsOneWidget);
        expect(find.widgetWithText(Pill, 'Solar'), findsNothing);
        expect(feed.drawerIds.last, isNull);
        expect(find.text('2 drawers'), findsOneWidget);
      },
    );

    testWidgets('in All, a card names every drawer that kept it', (
      tester,
    ) async {
      final feed = _TwoDrawerPaper();
      await pumpFeed(tester, feed, drawers: threeDrawers);

      final card = find.byType(PaperCard);
      expect(
        find.descendant(of: card, matching: find.text('Batteries')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Solar')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Robots')),
        findsNothing,
      );

      await tester.tap(find.widgetWithText(Pill, 'Solar'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: card, matching: find.text('Batteries')),
        findsNothing,
      );
    });
  });

  group('screen', () {
    testWidgets('shows a spinner while the first page loads', (tester) async {
      final feed = FakeFeedRepository(3)..gate = Completer();
      await tester.pumpWidget(
        MaterialApp(
          home: FeedScreen(
            viewModel: FeedViewModel(
              feed,
              FakeDrawerRepository(),
              FakeDeviceStore(),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      feed.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(PaperCard), findsNWidgets(3));
    });

    testWidgets('a card shows title, authors, source and date', (tester) async {
      await pumpFeed(tester, FakeFeedRepository(1));

      expect(find.text('Paper 0'), findsOneWidget);
      expect(find.text('Ada Lovelace, Alan Turing'), findsOneWidget);
      expect(find.textContaining('arXiv — Computer Science'), findsOneWidget);
      expect(find.textContaining('Nov 10'), findsOneWidget);
    });

    testWidgets('a pending drawer says Butine is reading', (tester) async {
      await pumpFeed(
        tester,
        FakeFeedRepository(0),
        status: DrawerStatus.pending,
      );
      expect(find.text('Butine is reading the latest papers…'), findsOneWidget);
    });

    testWidgets('a frozen drawer says so', (tester) async {
      await pumpFeed(
        tester,
        FakeFeedRepository(0),
        drawers: [
          drawer(DrawerStatus.ready),
          drawer(DrawerStatus.frozen, id: 2, name: 'Solar'),
        ],
      );

      await tester.tap(find.widgetWithText(Pill, 'Solar'));
      await tester.pumpAndSettle();
      expect(
        find.text('This drawer is frozen. Your plan includes fewer drawers.'),
        findsOneWidget,
      );
    });

    testWidgets('a ready drawer with nothing says No papers yet', (
      tester,
    ) async {
      await pumpFeed(tester, FakeFeedRepository(0));
      expect(find.text('No papers yet'), findsOneWidget);
    });

    testWidgets('an error offers Retry, which reloads', (tester) async {
      final feed = FakeFeedRepository(2)
        ..failure = http.ClientException('offline');
      await pumpFeed(tester, feed);
      expect(find.textContaining('Could not reach Butine'), findsOneWidget);

      feed.failure = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.byType(PaperCard), findsNWidgets(2));
    });

    testWidgets('scrolling to the bottom loads the next page, then the end', (
      tester,
    ) async {
      final feed = FakeFeedRepository(70);
      await pumpFeed(tester, feed);
      final list = find.byType(Scrollable).last; // not the pills' row

      await tester.scrollUntilVisible(
        find.text('Paper 69'),
        500,
        scrollable: list,
      );
      await tester.pumpAndSettle();
      expect(feed.offsets, [0, 50]);

      await tester.scrollUntilVisible(
        find.text("That's all for now"),
        500,
        scrollable: list,
      );
      expect(feed.offsets, [0, 50]);
    });

    testWidgets('pull to refresh reloads from the top', (tester) async {
      final feed = FakeFeedRepository(3);
      await pumpFeed(tester, feed);

      await tester.fling(find.text('Paper 0'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(feed.offsets, [0, 0]);
    });
  });
}

/// One paper, kept by drawers 1 and 2.
class _TwoDrawerPaper extends FakeFeedRepository {
  _TwoDrawerPaper() : super(1);

  @override
  Future<List<FeedPaperOut>> page({
    required int offset,
    required DateTime asOf,
    int? drawerId,
  }) async {
    drawerIds.add(drawerId);
    final p = paper(0);
    return [
      FeedPaperOut.fromJson({
        ...p.toJson(),
        'drawer_ids': [1, 2],
      }),
    ];
  }
}
