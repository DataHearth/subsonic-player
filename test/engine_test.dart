import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:subsonic_player/subsonic.dart';

Json _ok(Json payload) => {
  'subsonic-response': {
    'status': 'ok',
    'version': '1.16.1',
    'type': 'undertone',
    'serverVersion': '0.1.0',
    'openSubsonic': true,
    ...payload,
  },
};

Json _failed(int code, String message) => {
  'subsonic-response': {
    'status': 'failed',
    'version': '1.16.1',
    'error': {'code': code, 'message': message},
  },
};

/// A server answering [answers] by method name (`undertone/getMixes`), and
/// the requests it got.
(Subsonic, List<Uri>) _server(Map<String, Json> answers) {
  final asked = <Uri>[];
  final api = Subsonic(
    base: 'https://music.example.org',
    user: 'ann',
    password: 'sesame',
    client: MockClient((req) async {
      asked.add(req.url);
      final method = req.url.path
          .replaceFirst('/rest/', '')
          .replaceFirst(RegExp(r'\.view$'), '');
      return http.Response(
        jsonEncode(answers[method] ?? _failed(70, 'Not found')),
        200,
      );
    }),
  );
  return (api, asked);
}

Json _extensions(List<String> names) => _ok({
  'openSubsonicExtensions': [
    for (final n in names)
      {
        'name': n,
        'versions': [1],
      },
  ],
});

final _prefs = _ok({
  'preferences': {
    'enabled': true,
    'learnPlays': true,
    'learnSkips': false,
    'learnFavourites': true,
    'discovery': 2,
  },
});

void main() {
  test('no engine when extensions fail', () async {
    final (api, _) = _server({
      'getOpenSubsonicExtensions': _failed(0, 'Unknown method'),
    });
    expect(await api.engine(), isNull);
  });

  test('no engine when the server does not answer like Subsonic', () async {
    final api = Subsonic(
      base: 'https://music.example.org',
      user: 'ann',
      password: 'sesame',
      client: MockClient(
        (_) async => http.Response('<html>Not Found</html>', 404),
      ),
    );
    expect(await api.engine(), isNull);
  });

  test('no engine when undertone is absent', () async {
    final (api, asked) = _server({
      'getOpenSubsonicExtensions': _extensions(['formPost']),
    });
    expect(await api.engine(), isNull);
    expect(asked.where((u) => u.path.contains('undertone/')), isEmpty);
  });

  test('engine with features and preferences', () async {
    final (api, asked) = _server({
      'getOpenSubsonicExtensions': _extensions(['formPost', 'undertone']),
      'undertone/getFeatures': _ok({
        'features': [
          'mixes',
          'rediscover',
          'similarAlbums',
          'continuation',
          'preferences',
        ],
      }),
      'undertone/getPreferences': _prefs,
    });
    final engine = (await api.engine())!;
    expect(engine.features, {
      'mixes',
      'rediscover',
      'similarAlbums',
      'continuation',
      'preferences',
    });
    expect(engine.prefs.discovery, 2);
    expect(engine.prefs.enabled, isTrue);
    expect(engine.prefs.learnSkips, isFalse);
    expect(asked.map((u) => u.path), [
      '/rest/getOpenSubsonicExtensions.view',
      '/rest/undertone/getFeatures.view',
      '/rest/undertone/getPreferences.view',
    ]);
  });

  test('mix songs carry reason and new', () async {
    final (api, asked) = _server({
      'undertone/getMix': _ok({
        'mix': {
          'id': 'daily-1',
          'name': 'Power Metal',
          'subtitle': 'Helloween, Gamma Ray, Stratovarius',
          'coverArt': 'al-7',
          'song': [
            {
              'id': 's1',
              'title': 'Eagle Fly Free',
              'undertone': {'reason': 'Similar to Helloween', 'new': true},
            },
            {'id': 's2', 'title': 'Rebellion in Dreamland'},
          ],
        },
      }),
    });
    final (mix, songs) = await api.mix('daily-1');
    expect(asked.single.queryParameters['id'], 'daily-1');
    expect(mix.name, 'Power Metal');
    expect(mix.subtitle, 'Helloween, Gamma Ray, Stratovarius');
    expect(mix.coverArt, 'al-7');
    expect(songs.map((s) => s.id), ['s1', 's2']);
    expect(songs.first.reason, 'Similar to Helloween');
    expect(songs.first.isNew, isTrue);
    expect(songs.last.reason, isNull);
    expect(songs.last.isNew, isFalse);
  });

  test('mixes lists the heads', () async {
    final (api, _) = _server({
      'undertone/getMixes': _ok({
        'mixes': {
          'mix': [
            {
              'id': 'daily-1',
              'name': 'Power Metal',
              'subtitle': 'Helloween, Gamma Ray',
              'songCount': 30,
            },
          ],
        },
      }),
    });
    final mixes = await api.mixes();
    expect(mixes.single.id, 'daily-1');
    expect(mixes.single.songCount, 30);
    expect(mixes.single.coverArt, isNull);
  });

  test('rediscover and similar albums read the album list', () async {
    final albums = _ok({
      'albumList2': {
        'album': [
          {'id': 'al-1', 'name': 'Keeper'},
        ],
      },
    });
    final (api, asked) = _server({
      'undertone/getRediscover': albums,
      'undertone/getSimilarAlbums': albums,
    });
    expect((await api.rediscover()).single.name, 'Keeper');
    expect(asked.last.queryParameters['count'], '10');
    expect((await api.similarAlbums('al-9', count: 4)).single.id, 'al-1');
    expect(asked.last.path, '/rest/undertone/getSimilarAlbums.view');
    expect(asked.last.queryParameters['id'], 'al-9');
    expect(asked.last.queryParameters['count'], '4');
  });

  test('continuation sends the queue in order', () async {
    final (api, asked) = _server({
      'undertone/getContinuation': _ok({
        'songs': {
          'song': [
            {
              'id': 'd',
              'undertone': {'reason': 'More from Helloween', 'new': false},
            },
          ],
        },
      }),
    });
    final songs = await api.continuation(['a', 'b', 'c']);
    expect(songs.single.reason, 'More from Helloween');
    final url = asked.single;
    expect(url.path, '/rest/undertone/getContinuation.view');
    expect(url.query, contains('id=a&id=b&id=c'));
    expect(url.queryParametersAll['id'], ['a', 'b', 'c']);
    expect(url.queryParameters['count'], '20');
  });

  test('report play sends time in milliseconds and seconds played', () async {
    final (api, asked) = _server({'undertone/reportPlay': _ok({})});
    final started = DateTime.utc(2026, 12, 7, 20, 15, 3, 250);
    await api.reportPlay('s1', started: started, playedSeconds: 42);
    final q = asked.single.queryParameters;
    expect(asked.single.path, '/rest/undertone/reportPlay.view');
    expect(q['id'], 's1');
    expect(q['time'], '${started.millisecondsSinceEpoch}');
    expect(q['played'], '42');
  });

  test('set preferences sends only what changed', () async {
    final (api, asked) = _server({'undertone/setPreferences': _prefs});
    final prefs = await api.setPreferences(discovery: 4);
    final q = asked.single.queryParameters;
    expect(q['discovery'], '4');
    for (final k in [
      'enabled',
      'learnPlays',
      'learnSkips',
      'learnFavourites',
    ]) {
      expect(q.containsKey(k), isFalse, reason: k);
    }
    expect(prefs.learnSkips, isFalse);

    await api.setPreferences(enabled: false);
    expect(asked.last.queryParameters['enabled'], 'false');
    expect(asked.last.queryParameters.containsKey('discovery'), isFalse);
  });
}
