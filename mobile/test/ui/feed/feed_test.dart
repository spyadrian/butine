import 'dart:async';

import 'package:butine/data/api/butine_api.dart';
import 'package:butine/data/repositories/feed_repository.dart';
import 'package:butine/ui/core/components.dart';
import 'package:butine/ui/drawer/drawer_screen.dart';
import 'package:butine/ui/drawer/drawer_view_model.dart';
import 'package:butine/ui/feed/feed_screen.dart';
import 'package:butine/ui/feed/feed_view_model.dart';
import 'package:butine/ui/feed/nav_bar.dart';
import 'package:butine/ui/feed/paper_card.dart';
import 'package:butine/ui/paper/paper_screen.dart';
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

  /// When set, the papers served, in this order, in place of paper(i).
  List<FeedPaperOut>? served;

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
    if (served case final served?) {
      return served.sublist(
        offset.clamp(0, served.length),
        (offset + feedPageSize).clamp(0, served.length),
      );
    }
    final end = (offset + feedPageSize).clamp(0, total + shift);
    return [for (var i = offset; i < end; i++) paper(i - shift)];
  }
}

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

/// paper(i) as the server serves it: a top pick, in the lead section or not.
FeedPaperOut served(int i, {bool topPick = false, bool lead = false}) =>
    FeedPaperOut.fromJson({
      ...paper(i).toJson(),
      'headline': 'Headline $i',
      'top_pick': topPick || lead,
      'lead': lead,
      'key_figures': [
        if (topPick || lead) {'value': '$i×', 'label': 'faster'},
      ],
    });

/// Six hours after paper() was published.
DateTime _clock() => DateTime.utc(2026, 11, 10, 6);

/// The Retry button of a network error.
final retry = find.widgetWithText(ButineButton, 'Retry');

/// The papers' list, not the pills' row which scrolls sideways.
final feedList = find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

Future<FeedViewModel> pumpFeed(
  WidgetTester tester,
  FeedRepository feed, {
  DrawerStatus status = DrawerStatus.ready,
  List<DrawerOut>? drawers,
  FakeDeviceStore? store,
  FakeDrawerRepository? repo,
  DateTime Function() now = _clock,
}) async {
  repo ??= FakeDrawerRepository(drawers: drawers ?? [drawer(status)]);
  final vm = FeedViewModel(feed, repo, store ?? FakeDeviceStore(), now: now);
  await tester.pumpWidget(
    MaterialApp(
      home: FeedScreen(viewModel: vm),
      routes: {
        '/settings': (_) => const Text('Settings screen'),
        '/new-drawer': (_) => const Text('New drawer screen'),
        '/drawer': (context) => DrawerScreen(
          viewModel: DrawerViewModel(
            repo!,
            feed,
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
    testWidgets('without a drawer, All is chosen, then +', (tester) async {
      await pumpFeed(tester, FakeFeedRepository(0), drawers: []);

      final pills = tester.widgetList<Pill>(find.byType(Pill)).toList();
      expect(pills.map((p) => p.label), ['All']);
      expect(pills.single.selected, isTrue);

      await tester.tap(find.widgetWithIcon(RoundIconButton, Icons.add));
      await tester.pumpAndSettle();
      expect(find.text('New drawer screen'), findsOneWidget);
    });

    testWidgets('with a single drawer, All, its pill, then +', (tester) async {
      await pumpFeed(tester, FakeFeedRepository(1));

      final labels = tester
          .widgetList<Pill>(find.byType(Pill))
          .map((p) => p.label);
      expect(labels, ['All', 'Batteries']);
      expect(find.bySemanticsLabel('New drawer'), findsOneWidget);

      await tester.longPress(find.widgetWithText(Pill, 'Batteries'));
      await tester.pumpAndSettle();
      expect(find.text('Prompt of Batteries'), findsOneWidget);
    });

    testWidgets('deleting one of two drawers leaves All and the other pill', (
      tester,
    ) async {
      final feed = FakeFeedRepository(3);
      await pumpFeed(tester, feed, drawers: threeDrawers.take(2).toList());
      await tester.tap(find.widgetWithText(Pill, 'Solar'));
      await tester.pumpAndSettle();

      await tester.longPress(find.widgetWithText(Pill, 'Solar'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Delete drawer'), 100);
      await tester.tap(find.text('Delete drawer'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ButineButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(feed.drawerIds.last, isNull);
      final pills = tester.widgetList<Pill>(find.byType(Pill)).toList();
      expect(pills.map((p) => p.label), ['All', 'Batteries']);
      expect(pills.first.selected, isTrue);
    });

    testWidgets('All, one pill per drawer in order, then +', (tester) async {
      await pumpFeed(tester, FakeFeedRepository(1), drawers: threeDrawers);

      final labels = tester
          .widgetList<Pill>(find.byType(Pill))
          .map((p) => p.label);
      expect(labels, ['All', 'Batteries', 'Solar', 'Robots']);

      await tester.tap(find.bySemanticsLabel('New drawer'));
      await tester.pumpAndSettle();
      expect(find.text('New drawer screen'), findsOneWidget);
    });

    testWidgets('a pill filters the feed', (tester) async {
      final feed = FakeFeedRepository(2);
      await pumpFeed(tester, feed, drawers: threeDrawers);

      await tester.tap(find.widgetWithText(Pill, 'Solar'));
      await tester.pumpAndSettle();
      expect(feed.drawerIds.last, 2);

      await tester.tap(find.widgetWithText(Pill, 'All'));
      await tester.pumpAndSettle();
      expect(feed.drawerIds.last, isNull);
    });

    testWidgets('no line under the pills: no prompt, no drawer count', (
      tester,
    ) async {
      await pumpFeed(tester, FakeFeedRepository(2), drawers: threeDrawers);
      expect(find.text('3 drawers'), findsNothing);

      await tester.tap(find.widgetWithText(Pill, 'Solar'));
      await tester.pumpAndSettle();
      expect(find.text('Prompt of Solar'), findsNothing);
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

        await tester.scrollUntilVisible(find.text('Delete drawer'), 100);
        await tester.tap(find.text('Delete drawer'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ButineButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(find.byType(FeedScreen), findsOneWidget);
        expect(find.widgetWithText(Pill, 'Solar'), findsNothing);
        expect(feed.drawerIds.last, isNull);
        expect(find.text('All'), findsNWidgets(2)); // the title and its pill
      },
    );
  });

  group('layout', () {
    testWidgets('the header and the pills scroll away with the papers', (
      tester,
    ) async {
      await pumpFeed(tester, FakeFeedRepository(20), drawers: threeDrawers);
      final date = find.text('Tuesday, November 10');
      final pill = find.widgetWithText(Pill, 'Solar');
      final dateTop = tester.getTopLeft(date).dy;
      final pillTop = tester.getTopLeft(pill).dy;

      await tester.drag(feedList, const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(date).dy, lessThan(dateTop - 50));
      expect(tester.getTopLeft(pill).dy, lessThan(pillTop - 50));
    });

    testWidgets('the nav bar never hides the last card nor the end line', (
      tester,
    ) async {
      final feed = FakeFeedRepository(20);
      await pumpFeed(tester, feed);
      await tester.fling(feedList, const Offset(0, -2000), 3000);
      await tester.pumpAndSettle();

      final barTop = tester.getTopLeft(find.byType(FeedNavBar)).dy;
      expect(tester.getBottomLeft(find.text('Paper 19')).dy, lessThan(barTop));
      expect(
        tester.getBottomLeft(find.text("That's all for now")).dy,
        lessThan(barTop),
      );
    });

    testWidgets('the nav bar never hides the next page error', (tester) async {
      final feed = FakeFeedRepository(70);
      await pumpFeed(tester, feed);
      feed.failure = http.ClientException('offline');
      await tester.scrollUntilVisible(retry, 500, scrollable: feedList);
      await tester.pumpAndSettle();
      await tester.fling(feedList, const Offset(0, -2000), 3000);
      await tester.pumpAndSettle();

      final barTop = tester.getTopLeft(find.byType(FeedNavBar)).dy;
      expect(tester.getBottomLeft(retry).dy, lessThan(barTop));
    });
  });

  group('screen', () {
    testWidgets('a card shows its title and how long ago it came out', (
      tester,
    ) async {
      await pumpFeed(tester, FakeFeedRepository(1));

      expect(find.text('Paper 0'), findsOneWidget);
      expect(find.text('6h ago'), findsOneWidget);
    });

    testWidgets('a card opens the paper', (tester) async {
      await pumpFeed(tester, FakeFeedRepository(2));

      await tester.tap(find.text('Paper 1'));
      await tester.pumpAndSettle();
      expect(find.byType(PaperScreen), findsOneWidget);
      expect(find.text('Paper 1'), findsWidgets);
    });

    testWidgets('loading: a spinner while the first page comes', (
      tester,
    ) async {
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
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);

      feed.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Loading'), findsNothing);
      expect(find.byType(PaperCard), findsNWidgets(3));
    });

    testWidgets('pending drawer: Butine is reading, the page updates itself', (
      tester,
    ) async {
      await pumpFeed(
        tester,
        FakeFeedRepository(0),
        status: DrawerStatus.pending,
      );
      expect(find.text('Butine is reading the latest papers…'), findsOneWidget);
      expect(find.text('This page updates by itself.'), findsOneWidget);
      expect(find.byIcon(Icons.hourglass_top), findsOneWidget);
    });

    testWidgets('no papers yet: they arrive every morning', (tester) async {
      await pumpFeed(tester, FakeFeedRepository(0));
      expect(find.text('No papers yet'), findsOneWidget);
      expect(find.text('New papers arrive every morning.'), findsOneWidget);
      expect(find.byIcon(Icons.inbox_outlined), findsOneWidget);
    });

    testWidgets('no drawer yet: All asks to create one, which opens the form', (
      tester,
    ) async {
      await pumpFeed(tester, FakeFeedRepository(0), drawers: []);
      expect(find.text('No drawers yet'), findsOneWidget);
      expect(find.text('Create a drawer to follow a topic.'), findsOneWidget);
      expect(find.text('No papers yet'), findsNothing);

      await tester.tap(find.widgetWithText(ButineButton, 'New drawer'));
      await tester.pumpAndSettle();
      expect(find.text('New drawer screen'), findsOneWidget);
    });

    testWidgets('no drawer yet: loading and a network error come first', (
      tester,
    ) async {
      final feed = FakeFeedRepository(0)..gate = Completer();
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
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      expect(find.text('No drawers yet'), findsNothing);

      feed.failure = http.ClientException('offline');
      feed.gate!.complete();
      await tester.pumpAndSettle();
      expect(retry, findsOneWidget);
      expect(find.text('No drawers yet'), findsNothing);
    });

    testWidgets('with a drawer and no paper, All has no papers yet', (
      tester,
    ) async {
      await pumpFeed(tester, FakeFeedRepository(0));
      expect(find.text('No drawers yet'), findsNothing);
      expect(find.text('No papers yet'), findsOneWidget);
    });

    testWidgets(
      'deleting the last drawer goes back to All, which asks for one',
      (tester) async {
        final feed = FakeFeedRepository(0);
        await pumpFeed(tester, feed);
        await tester.tap(find.widgetWithText(Pill, 'Batteries'));
        await tester.pumpAndSettle();

        await tester.longPress(find.widgetWithText(Pill, 'Batteries'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text('Delete drawer'), 100);
        await tester.tap(find.text('Delete drawer'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ButineButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(feed.drawerIds.last, isNull);
        final pills = tester.widgetList<Pill>(find.byType(Pill)).toList();
        expect(pills.map((p) => p.label), ['All']);
        expect(pills.single.selected, isTrue);
        expect(find.text('No drawers yet'), findsOneWidget);
      },
    );

    testWidgets('frozen drawer: says so, and why', (tester) async {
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
      expect(find.text('This drawer is frozen'), findsOneWidget);
      expect(find.text('Your plan includes fewer drawers.'), findsOneWidget);
      expect(find.byIcon(Icons.ac_unit), findsOneWidget);
    });

    testWidgets('network error: a banner and Retry, which reloads', (
      tester,
    ) async {
      final feed = FakeFeedRepository(2)
        ..failure = http.ClientException('offline');
      await pumpFeed(tester, feed);
      expect(
        find.text(
          'Could not reach Butine. Check your connection and try again.',
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.wifi_off), findsOneWidget);
      expect(find.byType(PaperCard), findsNothing);

      feed.failure = null;
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(find.byType(PaperCard), findsNWidgets(2));
      expect(retry, findsNothing);
    });

    testWidgets('end of the list: scrolling loads pages, then That\'s all', (
      tester,
    ) async {
      final feed = FakeFeedRepository(70);
      await pumpFeed(tester, feed);
      expect(find.text("That's all for now"), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Paper 69'),
        500,
        scrollable: feedList,
      );
      await tester.pumpAndSettle();
      expect(feed.offsets, [0, 50]);

      await tester.scrollUntilVisible(
        find.text("That's all for now"),
        500,
        scrollable: feedList,
      );
      expect(find.byIcon(Icons.done_all), findsOneWidget);
      expect(feed.offsets, [0, 50]);
    });

    testWidgets('next page failed: the papers stay, Retry loads the page', (
      tester,
    ) async {
      final feed = FakeFeedRepository(70);
      await pumpFeed(tester, feed);

      feed.failure = http.ClientException('offline');
      await tester.scrollUntilVisible(retry, 500, scrollable: feedList);
      await tester.pumpAndSettle();
      expect(feed.offsets, [0, 50]);
      expect(find.textContaining('Could not reach Butine'), findsOneWidget);
      expect(find.text('Paper 49'), findsOneWidget);

      feed.failure = null;
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(feed.offsets, [0, 50, 50]);
      expect(retry, findsNothing);
      await tester.scrollUntilVisible(
        find.text('Paper 69'),
        500,
        scrollable: feedList,
      );
    });

    testWidgets('pull to refresh failed: the papers stay, Retry refreshes', (
      tester,
    ) async {
      final feed = FakeFeedRepository(3);
      await pumpFeed(tester, feed);

      feed.failure = http.ClientException('offline');
      await tester.fling(find.text('Paper 0'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(feed.offsets, [0, 0]);
      expect(find.text('Paper 0'), findsOneWidget);

      feed.failure = null;
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(feed.offsets, [0, 0, 0]);
      expect(retry, findsNothing);
    });

    testWidgets('pull to refresh reloads from the top', (tester) async {
      final feed = FakeFeedRepository(3);
      await pumpFeed(tester, feed);

      await tester.fling(find.text('Paper 0'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(feed.offsets, [0, 0]);
    });

    testWidgets('pull to refresh works on an empty feed too', (tester) async {
      final feed = FakeFeedRepository(0);
      await pumpFeed(tester, feed);

      await tester.fling(
        find.text('No papers yet'),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(feed.offsets, [0, 0]);
    });
  });

  group('top picks', () {
    /// Tall enough for every card to be built.
    void tallScreen(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    double top(WidgetTester tester, String text) =>
        tester.getRect(find.text(text)).top;

    testWidgets('the feed opens on the lead, in the order the server sets', (
      tester,
    ) async {
      tallScreen(tester);
      final feed = FakeFeedRepository(0)
        ..served = [
          served(7, lead: true),
          served(2, lead: true),
          served(5),
          served(1),
        ];
      await pumpFeed(tester, feed);

      expect(find.text('Top picks for you'), findsOneWidget);
      final heading = top(tester, 'Top picks for you');
      expect(top(tester, 'Headline 7'), greaterThan(heading));
      expect(top(tester, 'Headline 2'), greaterThan(top(tester, 'Headline 7')));
      expect(top(tester, 'Headline 5'), greaterThan(top(tester, 'Headline 2')));
      expect(top(tester, 'Headline 1'), greaterThan(top(tester, 'Headline 5')));
      // The lead's papers are big cards: their figures and original title.
      expect(find.text('7×'), findsOneWidget);
      expect(find.text('Paper 7'), findsOneWidget);
      expect(find.text('Paper 5'), findsNothing);
    });

    testWidgets('without a lead paper, the title opens the other matches', (
      tester,
    ) async {
      tallScreen(tester);
      final feed = FakeFeedRepository(0)..served = [served(5), served(1)];
      await pumpFeed(tester, feed);

      expect(find.text('Top picks for you'), findsOneWidget);
      final heading = top(tester, 'Top picks for you');
      expect(top(tester, 'Headline 5'), greaterThan(heading));
      expect(top(tester, 'Headline 1'), greaterThan(top(tester, 'Headline 5')));
      expect(find.byType(PaperCard), findsNWidgets(2));
    });

    testWidgets('a drawer opens on the title too', (tester) async {
      tallScreen(tester);
      final feed = FakeFeedRepository(0)..served = [served(5), served(1)];
      await pumpFeed(tester, feed, drawers: threeDrawers);

      await tester.tap(find.widgetWithText(Pill, 'Solar'));
      await tester.pumpAndSettle();
      expect(feed.drawerIds.last, 2);
      expect(find.text('Top picks for you'), findsOneWidget);
      expect(
        top(tester, 'Headline 5'),
        greaterThan(top(tester, 'Top picks for you')),
      );
    });

    group('an empty feed has no title', () {
      const title = 'Top picks for you';

      testWidgets('while loading', (tester) async {
        final feed = FakeFeedRepository(0)
          ..served = [served(5)]
          ..gate = Completer();
        await tester.pumpWidget(
          MaterialApp(
            home: FeedScreen(
              viewModel: FeedViewModel(
                feed,
                FakeDrawerRepository(drawers: [drawer(DrawerStatus.ready)]),
                FakeDeviceStore(),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.bySemanticsLabel('Loading'), findsOneWidget);
        expect(find.text(title), findsNothing);

        feed.gate!.complete();
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
      });

      testWidgets('on a network error', (tester) async {
        final feed = FakeFeedRepository(0)
          ..served = [served(5)]
          ..failure = http.ClientException('offline');
        await pumpFeed(tester, feed);
        expect(retry, findsOneWidget);
        expect(find.text(title), findsNothing);
      });

      testWidgets('in a pending drawer', (tester) async {
        await pumpFeed(
          tester,
          FakeFeedRepository(0),
          status: DrawerStatus.pending,
        );
        expect(
          find.text('Butine is reading the latest papers…'),
          findsOneWidget,
        );
        expect(find.text(title), findsNothing);
      });

      testWidgets('in a frozen drawer', (tester) async {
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
        expect(find.text('This drawer is frozen'), findsOneWidget);
        expect(find.text(title), findsNothing);
      });

      testWidgets('without a drawer', (tester) async {
        await pumpFeed(tester, FakeFeedRepository(0), drawers: []);
        expect(find.text('No drawers yet'), findsOneWidget);
        expect(find.text(title), findsNothing);
      });

      testWidgets('without a paper', (tester) async {
        await pumpFeed(tester, FakeFeedRepository(0));
        expect(find.text('No papers yet'), findsOneWidget);
        expect(find.text(title), findsNothing);
      });
    });

    testWidgets('a top pick out of the lead stays a big card in its place', (
      tester,
    ) async {
      tallScreen(tester);
      final feed = FakeFeedRepository(0)
        ..served = [
          served(7, lead: true),
          served(5),
          served(4, topPick: true),
          served(1),
        ];
      await pumpFeed(tester, feed);

      expect(top(tester, 'Headline 4'), greaterThan(top(tester, 'Headline 5')));
      expect(top(tester, 'Headline 1'), greaterThan(top(tester, 'Headline 4')));
      expect(find.text('4×'), findsOneWidget);
      expect(find.text('Paper 4'), findsOneWidget);
    });

    testWidgets('with a single drawer, the cards of All do not name it', (
      tester,
    ) async {
      tallScreen(tester);
      final feed = FakeFeedRepository(0)
        ..served = [served(7, lead: true), served(8)];
      await pumpFeed(tester, feed);

      expect(
        find.descendant(
          of: find.byType(PaperCard),
          matching: find.text('Batteries'),
        ),
        findsNothing,
      );
    });

    testWidgets('a big card names its drawers in All', (tester) async {
      tallScreen(tester);
      final feed = FakeFeedRepository(0)..served = [served(7, lead: true)];
      await pumpFeed(tester, feed, drawers: threeDrawers);

      expect(
        find.descendant(
          of: find.byType(PaperCard),
          matching: find.text('Batteries'),
        ),
        findsOneWidget,
      );
    });
  });
}
