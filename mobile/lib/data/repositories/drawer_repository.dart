import 'package:http/http.dart' as http;

import '../api/butine_api.dart';
import 'user_repository.dart';

/// The user's plan does not allow one more drawer (`403`).
class DrawerLimitReached implements Exception {
  const DrawerLimitReached();
}

/// The user's drawers.
class DrawerRepository {
  DrawerRepository(this._api, this._users);

  final ApiClient _api;
  final UserRepository _users;

  /// In creation order.
  Future<List<DrawerOut>> list() => _api.listDrawers(xUserId: _users.userId);

  Future<DrawerOut> create({
    required String name,
    required String icon,
    required String prompt,
  }) async {
    try {
      return await _api.createDrawer(
        xUserId: _users.userId,
        body: DrawerIn(name: name, icon: icon, prompt: prompt),
      );
    } on http.ClientException catch (e) {
      // The generated client only keeps the status in its message.
      if (e.message == 'HTTP 403') throw const DrawerLimitReached();
      rethrow;
    }
  }

  Future<void> delete(int id) =>
      _api.deleteDrawer(drawerId: id, xUserId: _users.userId);
}
