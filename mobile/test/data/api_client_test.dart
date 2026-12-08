import 'dart:convert';
import 'dart:io';

import 'package:butine/data/api/butine_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('allFeed sends the user id and decodes a feed', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    late HttpRequest seen;
    server.listen((request) {
      seen = request;
      request.response
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode([
            {
              'external_id': '2511.00001',
              'title': 'Solid-state batteries',
              'authors': ['Øystein Kvalvåg'],
              'abstract': 'We study…',
              'categories': ['cond-mat.str-el', 'hep-th'],
              'primary_category': 'cond-mat.str-el',
              'affiliation': 'INFN',
              'link': 'https://arxiv.org/abs/2511.00001',
              'published_at': null,
              'fetched_at': '2026-11-10T08:00:00Z',
              'source': 'arxiv',
              'headline': 'Batteries that last longer.',
              'score': 0.82,
              'drawer_ids': [3],
              'top_pick': false,
              'lead': false,
              'key_figures': [
                {'value': '2x', 'label': 'cycle life'},
              ],
              'has_code': true,
            },
          ]),
        )
        ..close();
    });
    final client = http.Client();
    addTearDown(client.close);
    final api = ButineApi(
      client,
      baseUrl: Uri.parse('http://${server.address.host}:${server.port}'),
    ).api;

    final feed = await api.allFeed(xUserId: 'u-1', limit: 50, offset: 0);

    expect(seen.uri.path, '/v1/feed');
    expect(seen.uri.queryParameters, {'limit': '50', 'offset': '0'});
    expect(seen.headers.value('x-user-id'), 'u-1');
    final paper = feed.single;
    expect(paper.title, 'Solid-state batteries');
    expect(paper.authors, ['Øystein Kvalvåg']);
    expect(paper.primaryCategory, 'cond-mat.str-el');
    expect(paper.affiliation.asString, 'INFN');
    expect(paper.headline.asString, 'Batteries that last longer.');
    expect(paper.publishedAt.hasNull, isTrue);
    expect(paper.fetchedAt, DateTime.utc(2026, 11, 10, 8));
    expect(paper.drawerIds, [3]);
    expect(paper.keyFigures.single.value, '2x');
    expect(paper.keyFigures.single.label, 'cycle life');
    expect(paper.hasCode.asBoolean, isTrue);
  });
}
