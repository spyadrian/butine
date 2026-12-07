import '../api/butine_api.dart';
import 'user_repository.dart';

const feedPageSize = 50;

/// The papers kept for the user's drawers.
class FeedRepository {
  FeedRepository(this._api, this._users);

  final ApiClient _api;
  final UserRepository _users;

  /// Newest first: all drawers together, or only [drawerId]'s papers.
  Future<List<FeedPaperOut>> page({required int offset, int? drawerId}) =>
      drawerId == null
      ? _api.allFeed(
          xUserId: _users.userId,
          limit: feedPageSize,
          offset: offset,
        )
      : _api.drawerFeed(
          drawerId: drawerId,
          xUserId: _users.userId,
          limit: feedPageSize,
          offset: offset,
        );
}
