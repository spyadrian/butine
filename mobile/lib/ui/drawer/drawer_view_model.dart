import 'package:flutter/foundation.dart';

import '../../data/api/butine_api.dart';
import '../../data/repositories/drawer_repository.dart';
import '../../data/repositories/feed_repository.dart';
import '../paper/paper_display.dart';

/// How many papers « Latest papers » shows.
const latestPapersCount = 3;

class DrawerViewModel extends ChangeNotifier {
  DrawerViewModel(
    this._drawers,
    this._feed,
    this.drawer, {
    this.now = DateTime.now,
  }) {
    if (drawer.status == DrawerStatus.ready) loadLatest();
  }

  final DrawerRepository _drawers;
  final FeedRepository _feed;
  final DrawerOut drawer;
  final DateTime Function() now;

  /// The drawer's newest matches, newest first, null until read. The
  /// server puts the lead top picks first: they are sorted back by date. Only a ready drawer reads them: a pending one has none yet, a
  /// frozen one shows none.
  List<FeedPaperOut>? latest;
  bool loadingLatest = false;
  Object? latestError;

  bool deleting = false;
  Object? error;

  Future<void> loadLatest() async {
    if (loadingLatest) return;
    loadingLatest = true;
    latestError = null;
    notifyListeners();
    try {
      final page = await _feed.page(
        offset: 0,
        asOf: now(),
        drawerId: drawer.id,
      );
      latest = ([...page]..sort((a, b) => b.date.compareTo(a.date)))
          .take(latestPapersCount)
          .toList();
    } catch (e) {
      latestError = e;
    } finally {
      loadingLatest = false;
      notifyListeners();
    }
  }

  /// Delete is asked again: forget the last failure.
  void clearError() {
    error = null;
    notifyListeners();
  }

  /// True once the drawer is gone.
  Future<bool> delete() async {
    if (deleting) return false;
    deleting = true;
    error = null;
    notifyListeners();
    try {
      await _drawers.delete(drawer.id);
      return true;
    } catch (e) {
      error = e;
      return false;
    } finally {
      deleting = false;
      notifyListeners();
    }
  }
}
