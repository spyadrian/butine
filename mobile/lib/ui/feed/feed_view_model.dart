import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/api/butine_api.dart';
import '../../data/device_store.dart';
import '../../data/repositories/drawer_repository.dart';
import '../../data/repositories/feed_repository.dart';

class FeedViewModel extends ChangeNotifier {
  FeedViewModel(
    this._feed,
    this._drawers,
    this._store, {
    this.now = DateTime.now,
    this.pollEvery = const Duration(seconds: 10),
  });

  final FeedRepository _feed;
  final DrawerRepository _drawers;
  final DeviceStore _store;

  /// The clock, set by tests.
  final DateTime Function() now;

  /// How often the drawers are checked while one is pending.
  final Duration pollEvery;
  Timer? _poll;
  bool _disposed = false;

  /// The previous open of the feed; null on the first one, where nothing is New.
  DateTime? _since;

  final List<FeedPaperOut> papers = [];
  List<DrawerOut> drawers = [];
  int? _selectedId; // null is All
  bool loading = false;
  bool done = false; // the last page came back short
  Object? error;

  /// The time the shown read started at, passed with each of its pages.
  DateTime? _readAt;

  /// Bumped by each reset: a page from an older one is dropped.
  int _generation = 0;

  /// The drawer whose feed is shown; null is All.
  DrawerOut? get selected =>
      drawers.where((d) => d.id == _selectedId).firstOrNull;

  /// Some shown drawer is still waiting for the worker: its papers are coming.
  bool get reading => (selected == null ? drawers : [selected!]).any(
    (d) => d.status == DrawerStatus.pending,
  );

  /// The shown drawer is past the plan's limit: it keeps no papers.
  bool get frozen => selected?.status == DrawerStatus.frozen;

  /// More than one drawer: a paper's drawers tell them apart.
  bool get severalDrawers => drawers.length > 1;

  /// The drawers that kept [paper], named on its card in All only, and only
  /// when there is more than one drawer to tell apart.
  List<DrawerOut> drawersOf(FeedPaperOut paper) =>
      severalDrawers && _selectedId == null
      ? drawers.where((d) => paper.drawerIds.contains(d.id)).toList()
      : const [];

  /// Fetched by Butine since the previous open of the feed.
  bool isNew(FeedPaperOut paper) =>
      _since != null && paper.fetchedAt.isAfter(_since!);

  /// Opening the feed moves the New line; refreshing it does not.
  Future<void> open() async {
    _since = await _store.lastFeedOpen();
    await _store.saveLastFeedOpen(now());
    return refresh();
  }

  /// Shows one drawer's feed, or All with null.
  Future<void> select(int? drawerId) {
    _selectedId = drawerId;
    papers.clear(); // another drawer's papers must not linger
    return refresh();
  }

  /// Starts again from the top, drawers included.
  Future<void> refresh() => _load(reset: true);

  Future<void> loadMore() => done ? Future.value() : _load(reset: false);

  /// Whether the load that failed was a refresh, not the next page.
  bool _failedReset = false;

  /// Does again the load that failed: a refresh, or the next page.
  Future<void> retry() => _failedReset ? refresh() : loadMore();

  Future<void> _load({required bool reset}) async {
    if (loading && !reset) return;
    final generation = reset ? ++_generation : _generation;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final List<FeedPaperOut> page;
      if (reset) {
        final readAt = _readAt = now();
        final (drawers, first) = await (
          _drawers.list(),
          _feed.page(offset: 0, asOf: readAt, drawerId: _selectedId),
        ).wait;
        if (generation != _generation) return;
        this.drawers = drawers;
        _watchPending();
        papers.clear();
        page = first;
      } else {
        page = await _feed.page(
          offset: papers.length,
          asOf: _readAt!,
          drawerId: _selectedId,
        );
        if (generation != _generation) return;
      }
      // Papers arriving on top push older ones down a page: skip repeats.
      final seen = {for (final p in papers) p.externalId};
      papers.addAll(page.where((p) => seen.add(p.externalId)));
      done = page.length < feedPageSize;
    } catch (e) {
      if (generation == _generation) {
        error = e; // shown with Retry
        _failedReset = reset;
      }
    } finally {
      if (generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Set<int> _pendingIds(List<DrawerOut> drawers) => {
    for (final d in drawers)
      if (d.status == DrawerStatus.pending) d.id,
  };

  /// While a drawer is pending, checks the drawers now and then; once it is
  /// no longer, starts again from the top to show its papers.
  void _watchPending() {
    _poll?.cancel();
    final pending = _pendingIds(drawers);
    if (pending.isEmpty) return;
    _poll = Timer(pollEvery, () async {
      final List<DrawerOut> latest;
      try {
        latest = await _drawers.list();
      } catch (_) {
        if (!_disposed) _watchPending(); // offline for now: try again later
        return;
      }
      if (_disposed) return;
      if (setEquals(_pendingIds(latest), pending)) {
        _watchPending();
      } else {
        await refresh();
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++; // a page still loading is dropped
    _poll?.cancel();
    super.dispose();
  }
}
