import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:subsonic_player/cache.dart';
import 'package:subsonic_player/offline.dart';
import 'package:subsonic_player/subsonic.dart';
import 'package:subsonic_player/theme.dart';
import 'package:subsonic_player/widgets.dart';

void main() {
  testWidgets('an open sheet follows a theme change', (tester) async {
    Future<void> pump(Brightness b) => tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(b),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showUtSheet<void>(
              context,
              title: 'Title',
              builder: (_) => const SizedBox(),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    (Color?, Color?) colours() => (
      tester.widget<Text>(find.text('Title')).style!.color,
      (tester
                  .widgetList<Container>(
                    find.ancestor(
                      of: find.text('Title'),
                      matching: find.byType(Container),
                    ),
                  )
                  .first
                  .decoration
              as BoxDecoration?)
          ?.color,
    );

    await pump(Brightness.dark);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(colours(), (UT.darkTokens.tx, UT.darkTokens.s1));

    await pump(Brightness.light);
    await tester.pumpAndSettle();
    expect(colours(), (UT.lightTokens.tx, UT.lightTokens.s1));
  });

  test('token auth builds a salted md5 and never sends the password', () {
    final api = Subsonic.login('https://music.example.org/', 'ann', 'sesame');
    final q = api.uri('ping').queryParameters;
    expect(api.uri('ping').path, '/rest/ping.view');
    expect(q['u'], 'ann');
    expect(q['t'], hasLength(32));
    expect(q['s'], isNotEmpty);
    expect(q.containsKey('p'), isFalse);
    expect(api.uri('ping').toString(), isNot(contains('sesame')));
  });

  test('an empty username means API key auth', () {
    final q = Subsonic.login(
      'https://x',
      '',
      'k123',
    ).uri('ping').queryParameters;
    expect(q['apiKey'], 'k123');
    expect(q.containsKey('u'), isFalse);
  });

  test('list parameters repeat the key', () {
    final u = Subsonic.login('https://x', 'a', 'b').uri('createPlaylist', {
      'name': 'n',
      'songId': ['1', '2'],
    });
    expect(u.queryParametersAll['songId'], ['1', '2']);
  });

  test('song format label', () {
    expect(
      Song.fromJson({
        'id': 1,
        'suffix': 'flac',
        'bitDepth': 16,
        'samplingRate': 44100,
      }).format,
      'FLAC 16/44.1',
    );
    expect(
      Song.fromJson({'id': 1, 'suffix': 'mp3', 'bitRate': 320}).format,
      'MP3 320',
    );
  });

  test('a downloaded album opens again from what was stored', () {
    final album = Album.fromJson({
      'id': 'al-1',
      'name': 'Keeper',
      'coverArt': 'c1',
      'song': [
        {
          'id': 's1',
          'title': 'One',
          'replayGain': {'trackGain': -3.5, 'albumGain': -6},
        },
        {'id': 's2', 'title': 'Two'},
      ],
    });
    final kept = Pack.fromJson(
      jsonDecode(jsonEncode(Pack.album(album).toJson())) as Json,
    );
    expect(kept.key, 'album:al-1');
    expect(kept.coverArt, 'c1');
    expect([for (final s in kept.songs) s.id], ['s1', 's2']);
    expect(Album.fromJson(kept.data).songs.first.gain, -6);
    expect(kept.songs.last.gain, isNull);
    expect(Pack.song(album.songs.last).songs.single.title, 'Two');
  });

  test(
    'a kept list answers at once, then says when the server moved',
    () async {
      var names = ['Rock'];
      Subsonic open(Directory dir, void Function() onFresh) =>
          Subsonic(
              base: 'https://x',
              user: 'a',
              password: 'b',
              client: MockClient(
                (_) async => http.Response(
                  jsonEncode({
                    'subsonic-response': {
                      'status': 'ok',
                      'genres': {
                        'genre': [
                          for (final n in names) {'value': n},
                        ],
                      },
                    },
                  }),
                  200,
                ),
              ),
            )
            ..keep = dir
            ..onFresh = onFresh;
      Future<List<String>> ask(Subsonic api) async => [
        for (final g in await api.genres(kept: true)) g.name,
      ];

      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      expect(await ask(open(dir, () {})), ['Rock']);

      names = ['Rock', 'Jazz'];
      var fresh = 0;
      final next = open(dir, () => fresh++);
      expect(await ask(next), ['Rock'], reason: 'the kept answer comes first');
      await pumpEventQueue();
      expect(fresh, 1);
      expect(await ask(next), ['Rock', 'Jazz']);

      final same = open(dir, () => fresh++);
      expect(await ask(same), ['Rock', 'Jazz']);
      await pumpEventQueue();
      expect(fresh, 1, reason: 'nothing moved, nobody is told');
    },
  );

  test('the cache drops its oldest files beyond the cap', () async {
    final dir = await Directory.systemTemp.createTemp('undertone-test');
    addTearDown(() => dir.delete(recursive: true));
    final now = DateTime.now();
    for (final (i, name) in ['old', 'mid', 'new'].indexed) {
      final f = File('${dir.path}/$name')..writeAsBytesSync(List.filled(10, 0));
      f.setLastModifiedSync(now.subtract(Duration(hours: 3 - i)));
    }
    await trimCache(dir, 25);
    expect(dir.listSync().map((f) => f.uri.pathSegments.last).toSet(), {
      'mid',
      'new',
    });
  });

  test('a download asks for no more than a piece at a time', () async {
    // The test binding answers 400 to every request otherwise.
    HttpOverrides.global = null;
    final body = List.generate(rangePiece * 2 + 5, (i) => i % 251);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) {
      final m = RegExp(r'bytes=(\d+)-(\d+)')
          .firstMatch(req.headers.value(HttpHeaders.rangeHeader) ?? '');
      final from = int.parse(m?[1] ?? '0');
      final to = min(int.parse(m?[2] ?? '${body.length}') + 1, body.length);
      if (m == null || to - from > rangePiece) {
        req.response.statusCode = HttpStatus.internalServerError;
      } else {
        req.response
          ..statusCode = HttpStatus.partialContent
          ..headers.contentType = ContentType('audio', 'flac')
          ..headers.set('content-range', 'bytes $from-${to - 1}/${body.length}')
          ..add(body.sublist(from, to));
      }
      req.response.close();
    });
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() {
      server.close(force: true);
      dir.deleteSync(recursive: true);
    });
    final file = File('${dir.path}/track');
    final d = download(Uri.parse('http://127.0.0.1:${server.port}/'), file);
    final tail = d.read(rangePiece - 3, null).expand((b) => b).toList();
    await d.done;
    expect(d.error, isNull);
    expect(file.readAsBytesSync(), body);
    expect(await tail, body.sublist(rangePiece - 3));
  });
}
