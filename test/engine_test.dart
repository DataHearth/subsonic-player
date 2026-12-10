import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

/// An engine whose preferences change with setPreferences, reached by runs
/// of the app that keep their answers in the same directory.
class _Engine {
  final prefs = <String, Object>{
    'enabled': true,
    'learnPlays': true,
    'learnSkips': false,
    'learnFavourites': true,
    'discovery': 2,
  };
  var online = true;

  /// When set, getPreferences answers what it read only once this completes.
  Future<void>? slowPreferences;

  /// When set, the next getMixes answers what it read only once this
  /// completes.
  Future<void>? slowMixes;

  Subsonic run(Directory keep, {void Function()? onFresh}) =>
      Subsonic(
          base: 'https://music.example.org',
          user: 'ann',
          password: 'sesame',
          client: MockClient((req) async {
            if (!online) throw http.ClientException('offline');
            final method = req.url.path
                .replaceFirst('/rest/', '')
                .replaceFirst(RegExp(r'\.view$'), '');
            if (method == 'undertone/setPreferences') {
              for (final MapEntry(:key, :value)
                  in req.url.queryParameters.entries) {
                if (prefs[key] is bool) prefs[key] = value == 'true';
                if (prefs[key] is int) prefs[key] = int.parse(value);
              }
            }
            final read = {...prefs};
            if (method == 'undertone/getPreferences') await slowPreferences;
            if (method == 'undertone/getMixes') {
              final slow = slowMixes;
              slowMixes = null;
              await slow;
            }
            // Mixes are made for a level: their name says which.
            final level = 'level ${read['discovery']}';
            final answer = switch (method) {
              'getOpenSubsonicExtensions' => _extensions(['undertone']),
              'undertone/getFeatures' => _ok({
                'features': ['mixes', 'preferences'],
              }),
              'undertone/getPreferences' ||
              'undertone/setPreferences' => _ok({'preferences': read}),
              'undertone/getMixes' => _ok({
                'mixes': {
                  'mix': [
                    {'id': 'daily-1', 'name': level},
                  ],
                },
              }),
              'undertone/getMix' => _ok({
                'mix': {
                  'id': 'daily-1',
                  'name': level,
                  'song': [
                    {'id': 's1', 'title': level},
                  ],
                },
              }),
              _ => _failed(70, 'Not found'),
            };
            return http.Response(jsonEncode(answer), 200);
          }),
        )
        ..keep = keep
        ..onFresh = onFresh;
}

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

  test('an unreachable server is not a server without an engine', () async {
    final api = Subsonic(
      base: 'https://music.example.org',
      user: 'ann',
      password: 'sesame',
      client: MockClient((_) async => throw http.ClientException('offline')),
    );
    await expectLater(api.engine(), throwsA(isA<Unreachable>()));
  });

  test(
    'a server that does not answer in time is said in plain words',
    () async {
      final api = Subsonic(
        base: 'https://music.example.org',
        user: 'ann',
        password: 'sesame',
        client: MockClient((_) async => throw TimeoutException('slow')),
      );
      await expectLater(
        api.ping(),
        throwsA(
          isA<Unreachable>().having(
            (e) => e.message,
            'message',
            'Can’t reach the server (no answer after 20 s)',
          ),
        ),
      );
    },
  );

  test('a failed request does not show its URL, which has the credentials', () {
    final api = Subsonic(
      base: 'https://music.example.org',
      user: 'ann',
      password: 'sesame',
      client: MockClient(
        (req) async =>
            throw http.ClientException('Failed host lookup', req.url),
      ),
    );
    expect(
      api.ping(),
      throwsA(
        isA<Unreachable>().having(
          (e) => e.message,
          'message',
          'Can’t reach the server (Failed host lookup)',
        ),
      ),
    );
  });

  test('a gateway answering for a server that is down is not a server '
      'without an engine', () async {
    for (final down in [
      http.Response('<html>Bad Gateway</html>', 502),
      http.Response(jsonEncode(_failed(0, 'Upstream unreachable')), 502),
      http.Response('Service Unavailable', 503),
      http.Response('', 504),
    ]) {
      final api = Subsonic(
        base: 'https://music.example.org',
        user: 'ann',
        password: 'sesame',
        client: MockClient((_) async => down),
      );
      await expectLater(
        api.engine(),
        throwsA(isA<Unreachable>()),
        reason: '${down.statusCode} ${down.body}',
      );
    }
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

  test('an engine without preferences keeps the features it has', () async {
    final (api, asked) = _server({
      'getOpenSubsonicExtensions': _extensions(['undertone']),
      'undertone/getFeatures': _ok({
        'features': ['mixes'],
      }),
    });
    final engine = (await api.engine())!;
    expect(engine.features, {'mixes'});
    expect(engine.prefs.enabled, isTrue);
    expect(asked.where((u) => u.path.contains('getPreferences')), isEmpty);
  });

  test('an engine whose upstream is slow is still an engine', () async {
    for (final slow in ['undertone/getFeatures', 'undertone/getPreferences']) {
      final (api, _) = _server({
        'getOpenSubsonicExtensions': _extensions(['undertone']),
        'undertone/getFeatures': _ok({
          'features': ['mixes', 'preferences'],
        }),
        'undertone/getPreferences': _prefs,
        slow: _failed(0, 'Upstream did not answer'),
      });
      await expectLater(
        api.engine(),
        throwsA(isA<Unreachable>()),
        reason: slow,
      );
    }
  });

  test('two API keys on one server are two accounts', () async {
    Subsonic key(String apiKey) => Subsonic(
      base: 'https://music.example.org',
      apiKey: apiKey,
      client: MockClient((req) async {
        final who = req.url.queryParameters['apiKey'] == 'KEY-A'
            ? 'ann'
            : 'bob';
        return http.Response(
          jsonEncode(
            req.url.path.endsWith('/tokenInfo.view')
                ? _ok({
                    'tokenInfo': {'username': who},
                  })
                : _failed(70, 'Not found'),
          ),
          200,
        );
      }),
    );
    final a = await key('KEY-A').identified();
    final b = await key('KEY-B').identified();
    expect(a.id, isNot(b.id));
    expect(a.keptPrefix, isNot(b.keptPrefix));
    expect(a.user, 'ann');
    expect(a.uri('ping').queryParameters.containsKey('u'), isFalse);
    expect(a.uri('ping').queryParameters['apiKey'], 'KEY-A');
    expect(Subsonic.fromJson(a.toJson()).id, a.id);
  });

  test('a server without tokenInfo keeps an API key login as it is', () async {
    final api = Subsonic(
      base: 'https://music.example.org',
      apiKey: 'KEY-A',
      client: MockClient(
        (_) async => http.Response(jsonEncode(_failed(70, 'Not found')), 200),
      ),
    );
    expect((await api.identified()).id, api.id);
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

  test('a mix is daily unless it says otherwise', () {
    expect(ServerMix.fromJson({'id': 'daily-1'}).kind, 'daily');
    expect(
      ServerMix.fromJson({'id': 'on-repeat', 'kind': 'listening'}).kind,
      'listening',
    );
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
    expect(songs.single.context, 'continuation');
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
    expect(q.containsKey('context'), isFalse);
  });

  test('report play says what recommended the song', () async {
    final (api, asked) = _server({'undertone/reportPlay': _ok({})});
    await api.reportPlay(
      's1',
      started: DateTime.utc(2026, 12, 7),
      playedSeconds: 42,
      context: 'mix',
    );
    expect(asked.single.queryParameters['context'], 'mix');
  });

  test('radio sends its seeds, eras and discovery level', () async {
    final (api, asked) = _server({
      'undertone/getRadio': _ok({
        'radio': {
          'song': [
            {
              'id': 'd',
              'undertone': {'reason': 'Similar to Helloween', 'new': true},
            },
          ],
        },
      }),
    });
    final songs = await api.radio((
      seeds: ['ar-1', 's-2'],
      eras: [1980, 1990],
      discovery: 3,
    ));
    expect(songs.single.id, 'd');
    expect(songs.single.context, 'radio');
    final url = asked.single;
    expect(url.path, '/rest/undertone/getRadio.view');
    expect(url.queryParametersAll['seed'], ['ar-1', 's-2']);
    expect(url.queryParametersAll['era'], ['1980', '1990']);
    expect(url.queryParameters['discovery'], '3');
    expect(url.queryParametersAll.containsKey('exclude'), isFalse);
  });

  test('more of a radio leaves out what it already gave', () async {
    final (api, asked) = _server({
      'undertone/getRadio': _ok({
        'radio': {'song': const []},
      }),
    });
    await api.radio(
      (seeds: ['ar-1'], eras: const [], discovery: 2),
      exclude: ['a', 'b'],
    );
    final all = asked.single.queryParametersAll;
    expect(all['exclude'], ['a', 'b']);
    expect(all.containsKey('era'), isFalse);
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

  group('kept preferences', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('undertone-test'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('the next run starts from the preferences set last', () async {
      final engine = _Engine();
      final first = engine.run(dir);
      expect((await first.engine())!.prefs.enabled, isTrue);
      await first.setPreferences(enabled: false, learnPlays: false);

      engine.online = false;
      final offline = (await engine.run(dir).engine())!.prefs;
      expect(offline.enabled, isFalse);
      expect(offline.learnPlays, isFalse);

      engine
        ..online = true
        ..slowPreferences = Completer<void>().future;
      final online = (await engine.run(dir).engine())!.prefs;
      expect(online.enabled, isFalse, reason: 'the kept answer comes first');
      expect(online.learnPlays, isFalse);
    });

    test(
      'a check sent before the change does not bring back the old preferences',
      () async {
        final engine = _Engine();
        await engine.run(dir).engine();

        // Changed from elsewhere between two runs: the check of the next run
        // differs from what was kept, and is on its way when the user turns
        // recommendations off.
        engine.prefs['discovery'] = 3;
        final slow = Completer<void>();
        engine.slowPreferences = slow.future;
        var fresh = 0;
        final second = engine.run(dir, onFresh: () => fresh++);
        expect((await second.engine())!.prefs.enabled, isTrue);
        await second.setPreferences(enabled: false);
        slow.complete();
        await pumpEventQueue();
        expect(fresh, 0, reason: 'the stale check is not news');

        engine.online = false;
        final next = (await engine.run(dir).engine())!.prefs;
        expect(next.enabled, isFalse);
        expect(next.discovery, 3);
      },
    );

    test('a new level gives its mixes at once', () async {
      final engine = _Engine();
      final first = engine.run(dir);
      await first.mixes();
      await first.mix('daily-1');

      var fresh = 0;
      final second = engine.run(dir, onFresh: () => fresh++);
      expect((await second.mixes()).single.name, 'level 2');
      expect((await second.mix('daily-1')).$1.name, 'level 2');
      await pumpEventQueue();
      expect(fresh, 0, reason: 'the server still says level 2');

      await second.setPreferences(discovery: 4);
      expect((await second.mixes()).single.name, 'level 4');
      final (mix, songs) = await second.mix('daily-1');
      expect(mix.name, 'level 4');
      expect(songs.single.title, 'level 4');

      engine.online = false;
      final offline = engine.run(dir);
      expect((await offline.mixes()).single.name, 'level 4');
      expect((await offline.mix('daily-1')).$1.name, 'level 4');
    });

    test('an engine removed since the last run is forgotten', () async {
      await _Engine().run(dir).engine();

      final plain = <List<String>>[];
      for (var run = 1; run <= 3; run++) {
        final asked = <String>[];
        late Subsonic api;
        Engine? after;
        var fresh = 0;
        api =
            Subsonic(
                base: 'https://music.example.org',
                user: 'ann',
                password: 'sesame',
                client: MockClient((req) async {
                  asked.add(req.url.path);
                  return http.Response(
                    jsonEncode(_failed(70, 'Not found')),
                    200,
                  );
                }),
              )
              ..keep = dir
              ..onFresh = () {
                fresh++;
                api.engine().then((e) => after = e);
              };
        final first = await api.engine();
        await pumpEventQueue();
        if (run == 1) {
          expect(first, isNotNull, reason: 'the kept answer comes first');
          expect(after, isNull, reason: 'the fresh answer removes it');
        } else {
          expect(first, isNull, reason: 'run $run');
          expect(fresh, 0, reason: 'run $run');
          plain.add(asked);
        }
      }
      for (final asked in plain) {
        expect(asked, ['/rest/getOpenSubsonicExtensions.view']);
      }
    });

    test('a mixes check sent before a level change keeps nothing', () async {
      final engine = _Engine();
      await engine.run(dir).mixes();

      final slow = Completer<void>();
      engine.slowMixes = slow.future;
      var fresh = 0;
      final second = engine.run(dir, onFresh: () => fresh++);
      expect((await second.mixes()).single.name, 'level 2');
      await second.setPreferences(discovery: 4);
      final after = second.mixes();
      slow.complete();
      expect((await after).single.name, 'level 4');
      await pumpEventQueue();
      expect(fresh, 0, reason: 'the stale check is not news');

      engine.online = false;
      expect((await engine.run(dir).mixes()).single.name, 'level 4');
    });
  });
}
