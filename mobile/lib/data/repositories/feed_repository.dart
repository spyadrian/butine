import '../api/butine_api.dart';
import 'user_repository.dart';

const feedPageSize = 50;

/// The papers kept for the user's drawers.
class FeedRepository {
  FeedRepository(this._api, this._users);

  final ApiClient _api;
  final UserRepository _users;

  /// All drawers together, or only [drawerId]'s papers, in the order the
  /// server sets: the lead top picks, then newest first. Every page of one
  /// read passes the same [asOf], so that no paper is repeated or skipped.
  Future<List<FeedPaperOut>> page({
    required int offset,
    required DateTime asOf,
    int? drawerId,
  }) {
    final at = asOf.toUtc().toIso8601String();
    return drawerId == null
        ? _api.allFeed(
            xUserId: _users.userId,
            limit: feedPageSize,
            offset: offset,
            asOf: at,
          )
        : _api.drawerFeed(
            drawerId: drawerId,
            xUserId: _users.userId,
            limit: feedPageSize,
            offset: offset,
            asOf: at,
          );
  }
}
