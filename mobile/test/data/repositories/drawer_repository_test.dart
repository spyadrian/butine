import 'dart:convert';

import 'package:butine/data/api/butine_api.dart';
import 'package:butine/data/repositories/drawer_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../ui/onboarding/onboarding_test.dart' show FakeUserRepository;

DrawerRepository drawersAnswering(int status, [List<http.Request>? calls]) =>
    DrawerRepository(
      ButineApi(
        MockClient((request) async {
          calls?.add(request);
          return http.Response(
            jsonEncode({
              'id': 1,
              'name': 'Batteries',
              'icon': 'bolt',
              'prompt': 'Solid-state electrolytes',
              'created_at': '2026-11-11T08:00:00Z',
              'status': 'pending',
            }),
            status,
            headers: {'content-type': 'application/json'},
          );
        }),
        baseUrl: Uri.parse('http://test'),
      ).api,
      FakeUserRepository()..userId = 'u-1',
    );

void main() {
  test('create posts the drawer as the device user', () async {
    final calls = <http.Request>[];

    await drawersAnswering(201, calls).create(
      name: 'Batteries',
      icon: 'bolt',
      prompt: 'Solid-state electrolytes',
    );

    final request = calls.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/v1/drawers');
    expect(request.headers['x-user-id'], 'u-1');
    expect(jsonDecode(request.body), {
      'name': 'Batteries',
      'icon': 'bolt',
      'prompt': 'Solid-state electrolytes',
    });
  });

  test('delete removes the drawer as the device user', () async {
    final calls = <http.Request>[];

    await drawersAnswering(204, calls).delete(7);

    final request = calls.single;
    expect(request.method, 'DELETE');
    expect(request.url.path, '/v1/drawers/7');
    expect(request.headers['x-user-id'], 'u-1');
  });

  test('a failed delete throws', () async {
    expect(drawersAnswering(500).delete(7), throwsA(anything));
  });

  test('list reads the drawers as the device user', () async {
    final calls = <http.Request>[];
    final drawers = DrawerRepository(
      ButineApi(
        MockClient((request) async {
          calls.add(request);
          return http.Response('[]', 200);
        }),
        baseUrl: Uri.parse('http://test'),
      ).api,
      FakeUserRepository()..userId = 'u-1',
    );

    expect(await drawers.list(), isEmpty);
    expect(calls.single.url.path, '/v1/drawers');
    expect(calls.single.headers['x-user-id'], 'u-1');
  });

  test('a 403 means the plan limit is reached', () async {
    expect(
      drawersAnswering(403).create(name: 'a', icon: 'bolt', prompt: 'b'),
      throwsA(isA<DrawerLimitReached>()),
    );
  });

  test('other failures stay client exceptions', () async {
    expect(
      drawersAnswering(500).create(name: 'a', icon: 'bolt', prompt: 'b'),
      throwsA(isA<http.ClientException>()),
    );
  });
}
