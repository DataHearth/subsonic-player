import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subsonic_player/app.dart';
import 'package:subsonic_player/library.dart';
import 'package:subsonic_player/main.dart';
import 'package:subsonic_player/now_playing.dart';
import 'package:subsonic_player/radio.dart';
import 'package:subsonic_player/stream_check.dart';
import 'package:subsonic_player/subsonic.dart';
import 'package:subsonic_player/theme.dart';
import 'package:subsonic_player/widgets.dart';

/// Every request the fake server got.
final asked = <Uri>[];

/// The stations of the fake server, by id.
final _stations = <String, Json>{};

/// Whether the fake account may change them.
var _admin = true;

String _method(Uri u) =>
    u.path.replaceFirst('/rest/', '').replaceFirst(RegExp(r'\.view$'), '');

Uri _ask(String method) => asked.singleWhere((u) => _method(u) == method);

Json _station(String id, Map<String, String> q) => {
  'id': id,
  'name': q['name'],
  'streamUrl': q['streamUrl'],
  'homePageUrl': ?q['homepageUrl'],
};

Json _answer(Uri url) {
  final q = url.queryParameters;
  final method = _method(url);
  if (method.endsWith('InternetRadioStation')) {
    if (!_admin) {
      return {
        'status': 'failed',
        'error': {'code': 50, 'message': 'Admins only'},
      };
    }
    final id = q['id'] ?? 'st-new';
    method.startsWith('delete')
        ? _stations.remove(id)
        : _stations[id] = _station(id, q);
  }
  return {
    'status': 'ok',
    if (method == 'getInternetRadioStations')
      'internetRadioStations': {
        'internetRadioStation': [..._stations.values],
      },
  };
}

Subsonic _server() => Subsonic(
  base: 'https://music.example.org',
  user: 'ann',
  password: 'sesame',
  client: MockClient((req) async {
    asked.add(req.url);
    return http.Response(
      jsonEncode({'subsonic-response': _answer(req.url)}),
      200,
    );
  }),
);

Future<void> _pump(WidgetTester tester, Widget screen) async {
  tester.view
    ..physicalSize = const Size(800, 3000)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      scaffoldMessengerKey: messengerKey,
      theme: buildTheme(Brightness.dark),
      home: Scaffold(body: screen),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _tap(String label) =>
    find.byWidgetPredicate((w) => w is Tap && w.label == label);

Future<void> _press(WidgetTester tester, Finder what) async {
  await tester.tap(what);
  // The check of a link reads a stream, whose end the test's fake clock does
  // not see.
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// The web the stations' links lead to.
Future<http.Response> _radio(http.Request req) async {
  final (int status, String type, String body) = switch (req.url.path) {
    '/fip' || '/rock' || '/groove' => (200, 'audio/mpeg', 'ID3'),
    '/live.pls' => (
      200,
      'audio/x-scpls',
      '[playlist]\nNumberOfEntries=2\nFile1=https://radio.example.org/fip\n'
          'Title1=FIP\nFile2=https://radio.example.org/rock\n',
    ),
    '/live.m3u' => (200, 'audio/x-mpegurl', '#EXTM3U\n#EXTINF:-1,FIP\nfip\n'),
    '/loop.m3u' => (200, 'audio/x-mpegurl', 'loop.m3u\n'),
    '/hls/index.m3u8' || '/hls/play' => (
      200,
      'application/vnd.apple.mpegurl',
      '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-STREAM-INF:BANDWIDTH=1\nlow.m3u8\n',
    ),
    '/site' => (200, 'text/html; charset=utf-8', '<!DOCTYPE html><html>'),
    '/down' => throw http.ClientException('refused'),
    _ => (404, 'text/plain', 'no'),
  };
  return http.Response(body, status, headers: {'content-type': type});
}

Finder _field(int i) => find.byType(TextField).at(i);

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    app.prefs = await SharedPreferences.getInstance();
    final support = Directory.systemTemp.createTempSync('undertone-test');
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => support.path,
        );
    await app.initOffline();
  });

  setUp(() {
    asked.clear();
    streamClient = () => MockClient(_radio);
    _admin = true;
    _stations
      ..clear()
      ..['st-1'] = {
        'id': 'st-1',
        'name': 'FIP',
        'streamUrl': 'https://radio.example.org/fip',
        'homePageUrl': 'https://www.example.org/fip',
      };
    app
      ..api = _server()
      ..live = null;
  });

  for (final (where, screen) in [
    ('library', const LibraryScreen() as Widget),
    ('radio tab', const RadioScreen()),
  ]) {
    testWidgets('a station is renamed and gets a new URL from the $where', (
      tester,
    ) async {
      await _pump(tester, screen);
      await _press(tester, _tap('Options for FIP'));
      await _press(tester, find.text('Edit station'));
      await tester.enterText(_field(0), 'FIP Rock');
      await tester.enterText(_field(1), 'https://radio.example.org/rock');
      await _press(tester, find.text('Save').last);

      final q = _ask('updateInternetRadioStation').queryParameters;
      expect(q['id'], 'st-1');
      expect(q['name'], 'FIP Rock');
      expect(q['streamUrl'], 'https://radio.example.org/rock');
      // Left out, the server would clear it.
      expect(q['homepageUrl'], 'https://www.example.org/fip');
      expect(find.text('Edit station'), findsNothing);
      expect(find.text('FIP Rock'), findsOneWidget);
      expect(find.text('FIP'), findsNothing);
    });

    testWidgets('a station is deleted from the $where, once confirmed', (
      tester,
    ) async {
      await _pump(tester, screen);
      await _press(tester, _tap('Options for FIP'));
      await _press(tester, find.text('Delete station'));
      expect(_stations, isNotEmpty);
      await _press(tester, find.text('Delete'));
      expect(_ask('deleteInternetRadioStation').queryParameters['id'], 'st-1');
      expect(find.text('FIP'), findsNothing);
    });
  }

  testWidgets('the library adds a station under Radios, and a playlist '
      'elsewhere', (tester) async {
    await _pump(tester, const LibraryScreen());
    expect(_tap('Create playlist'), findsOneWidget);
    await _press(tester, find.text('Radios'));
    await _press(tester, _tap('Add a station'));
    await tester.enterText(_field(0), 'Groove Salad');
    await tester.enterText(_field(1), 'radio.example.org/groove');
    await _press(tester, find.text('Add station'));
    expect(find.text('Enter an http or https stream URL'), findsOneWidget);
    await tester.enterText(_field(1), 'https://radio.example.org/groove');
    await _press(tester, find.text('Add station'));
    expect(find.text('Groove Salad'), findsOneWidget);
  });

  testWidgets('a station can be managed from the grid', (tester) async {
    await _pump(tester, const LibraryScreen());
    await _press(tester, _tap('Show as grid'));
    await _press(tester, _tap('Options for FIP'));
    expect(find.text('Edit station'), findsOneWidget);
  });

  testWidgets('a refused change keeps what was typed and says why', (
    tester,
  ) async {
    _admin = false;
    await _pump(tester, const LibraryScreen());
    await _press(tester, _tap('Options for FIP'));
    await _press(tester, find.text('Edit station'));
    await tester.enterText(_field(0), 'Mine');
    await _press(tester, find.text('Save').last);
    expect(find.text('Admins only'), findsOneWidget);
    expect(find.text('Mine'), findsOneWidget);
  });

  testWidgets('the station playing takes its new name', (tester) async {
    app.live = Station.fromJson(_stations['st-1']!);
    await _pump(tester, const LibraryScreen());
    await _press(tester, _tap('Options for FIP'));
    await _press(tester, find.text('Edit station'));
    await tester.enterText(_field(0), 'FIP Rock');
    await _press(tester, find.text('Save').last);
    expect(app.live?.name, 'FIP Rock');
  });

  test('a change is seen at once, even right after a kept answer', () async {
    final dir = Directory.systemTemp.createTempSync('undertone-kept');
    addTearDown(() => dir.deleteSync(recursive: true));
    await (_server()..keep = dir).stations(kept: true);
    final next = _server()..keep = dir;
    expect((await next.stations(kept: true)).single.name, 'FIP');
    await next.updateStation(
      Station('st-1', 'FIP Rock', 'https://radio.example.org/rock'),
    );
    expect((await next.stations(kept: true)).single.name, 'FIP Rock');
  });

  group('the check of a link', () {
    const at = 'https://radio.example.org';

    test('takes a stream as it is', () async {
      expect(await checkStream('$at/fip'), (
        url: '$at/fip',
        problem: null,
        refused: false,
      ));
      expect((await checkStream('$at/hls/index.m3u8')).url, contains('.m3u8'));
    });

    test('follows a playlist file to its stream', () async {
      expect((await checkStream('$at/live.pls')).url, '$at/fip');
      expect((await checkStream('$at/live.m3u')).url, '$at/fip');
      expect((await checkStream('$at/loop.m3u')).refused, isTrue);
    });

    test('marks HLS without its extension for the player', () async {
      expect((await checkStream('$at/hls/play')).url, '$at/hls/play#live.m3u8');
    });

    test('refuses web pages, and only doubts the rest', () async {
      for (final link in [
        '$at/site',
        'https://www.youtube.com/watch?v=x',
        'https://youtu.be/x',
        'ftp://radio.example.org/fip',
      ]) {
        expect((await checkStream(link)).refused, isTrue, reason: link);
      }
      for (final link in ['$at/gone', '$at/down']) {
        final found = await checkStream(link);
        expect(found.problem, isNotNull, reason: link);
        expect(found.refused, isFalse, reason: link);
      }
    });
  });

  testWidgets('a web page is refused, a doubtful link is saved if asked '
      'again', (tester) async {
    await _pump(tester, const LibraryScreen());
    await _press(tester, _tap('Options for FIP'));
    await _press(tester, find.text('Edit station'));
    await tester.enterText(_field(1), 'https://www.youtube.com/watch?v=x');
    await _press(tester, find.text('Save'));
    expect(find.textContaining('A YouTube link'), findsOneWidget);
    expect(find.text('Save anyway'), findsNothing);

    await tester.enterText(_field(1), 'https://radio.example.org/down');
    await tester.pump();
    expect(find.textContaining('A YouTube link'), findsNothing);
    await _press(tester, find.text('Save'));
    expect(_stations['st-1']!['streamUrl'], endsWith('/fip'));
    await _press(tester, find.text('Save anyway'));
    expect(_stations['st-1']!['streamUrl'], endsWith('/down'));
  });

  testWidgets('a playlist file is saved as the stream it names', (
    tester,
  ) async {
    await _pump(tester, const LibraryScreen());
    await _press(tester, _tap('Options for FIP'));
    await _press(tester, find.text('Edit station'));
    await tester.enterText(_field(1), 'https://radio.example.org/live.pls');
    await _press(tester, find.text('Save'));
    expect(_stations['st-1']!['streamUrl'], 'https://radio.example.org/fip');
  });

  test('the title a stream carries is read as artist and title', () {
    (String?, String?) read(String? s) {
      final now = OnAir.parse(s);
      return (now?.title, now?.artist);
    }

    expect(read('Pantera - Walk'), ('Walk', 'Pantera'));
    expect(read('AC/DC - T.N.T. - Live'), ('T.N.T. - Live', 'AC/DC'));
    expect(read('Le journal'), ('Le journal', null));
    for (final nothing in [null, '', ' - ', '-']) {
      expect(read(nothing), (null, null));
    }
  });

  testWidgets('the song on air shows in both players, and not on the next '
      'station', (tester) async {
    app.live = Station.fromJson(_stations['st-1']!);
    app.icyChanged('Pantera - Walk');
    await _pump(tester, const MiniPlayer());
    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('Pantera · FIP'), findsOneWidget);
    await _pump(tester, const NowPlayingScreen());
    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('Pantera'), findsOneWidget);
    expect(find.text('FIP'), findsOneWidget);

    app.icyChanged('FIP');
    expect(app.onAir, isNull);

    app.icyChanged('Pantera - Walk');
    // The player never finishes loading a station in a test.
    app
        .playStation(Station('st-2', 'Nova', 'https://radio.example.org/nova'))
        .ignore();
    expect(app.onAir, isNull);
    app.icyChanged('Orelsan - Basique');
    expect(app.onAir?.title, 'Basique');
    app.player.pause().ignore();
    await tester.pumpAndSettle();
  });
}
