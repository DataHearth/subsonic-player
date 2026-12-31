import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subsonic_player/album.dart';
import 'package:subsonic_player/app.dart';
import 'package:subsonic_player/cache.dart';
import 'package:subsonic_player/radio.dart';
import 'package:subsonic_player/subsonic.dart';
import 'package:subsonic_player/theme.dart';
import 'package:subsonic_player/widgets.dart';

// Apart from continuation_test.dart, like play_order_test.dart: every test
// here starts a queue, and the player's load waits for a platform the tests
// do not have.

Json _ok(Json payload) => {
  'subsonic-response': {'status': 'ok', 'version': '1.16.1', ...payload},
};

Json _song(String id) => {
  'id': id,
  'title': 'Song $id',
  'artist': 'Helloween',
  'duration': 200,
};

/// Every request a fake server got.
final asked = <Uri>[];

String _method(Uri u) =>
    u.path.replaceFirst('/rest/', '').replaceFirst(RegExp(r'\.view$'), '');

Iterable<Uri> _asks(String method) => asked.where((u) => _method(u) == method);

/// What the fake server's radio answers when nothing is excluded.
var _firstBatch = ['d', 'e'];

/// The artist's top songs on the fake server.
var _top = <String>[];

/// The cover id of the artist's photo on the fake server.
String? _photo;

/// The error the fake server's radio answers with, when it has one.
String? _radioError;

final _server = Subsonic(
  base: 'https://music.example.org',
  user: 'ann',
  password: 'sesame',
  client: MockClient((req) async {
    asked.add(req.url);
    final answer = switch (_method(req.url)) {
      'undertone/getRadio' when _radioError != null => {
        'subsonic-response': {
          'status': 'failed',
          'version': '1.16.1',
          'error': {'code': 0, 'message': _radioError},
        },
      },
      'undertone/getRadio' => _ok({
        'radio': {
          'song': [
            for (final id
                in req.url.queryParametersAll.containsKey('exclude')
                    ? ['d', 'e']
                    : _firstBatch)
              _song(id),
          ],
        },
      }),
      'undertone/getContinuation' => _ok({
        'songs': {
          'song': [_song('x')],
        },
      }),
      'getArtist' => _ok({
        'artist': {'id': 'ar-1', 'name': 'Helloween', 'coverArt': ?_photo},
      }),
      'getTopSongs' => _ok({
        'topSongs': {
          'song': [for (final id in _top) _song(id)],
        },
      }),
      'getSimilarSongs' => _ok({
        'similarSongs': {
          'song': [_song('s')],
        },
      }),
      _ => _ok(const {}),
    };
    return http.Response(jsonEncode(answer), 200);
  }),
);

Engine _engine(Set<String> features, {int discovery = 2}) => Engine(
  features,
  EnginePrefs.fromJson({'enabled': true, 'discovery': discovery}),
);

/// Enough for a cover to be read from the disk, or refused by the network.
const _diskTime = Duration(milliseconds: 200);

/// A PNG of one transparent pixel.
final _pixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

const RadioTuning _tuning = (seeds: ['ar-1'], eras: [1980], discovery: 3);

List<String> _ids() => [for (final s in app.queue) s.id];

Future<void> _pump(
  WidgetTester tester,
  Widget screen, [
  Brightness brightness = Brightness.dark,
]) async {
  tester.view
    ..physicalSize = const Size(800, 4000)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      scaffoldMessengerKey: messengerKey,
      theme: buildTheme(brightness),
      home: Scaffold(body: screen),
    ),
  );
  await tester.pumpAndSettle();
}

/// Starts a queue of a, b, c on its last track.
Future<void> _playToTheEnd(WidgetTester tester, {RadioTuning? radio}) async {
  unawaited(
    app.play(
      [
        for (final id in ['a', 'b', 'c']) Song.fromJson(_song(id)),
      ],
      index: 2,
      radio: radio,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      's.savedRadios': jsonEncode([
        {
          'name': 'Speed',
          'seeds': [
            {'id': 'ar-1', 'label': 'Helloween', 'art': null},
            {'id': 'al-2', 'label': 'Keeper', 'art': null},
          ],
          'discovery': 4,
          'discoveryChosen': true,
          'energy': 'Driving',
          'tempoMin': 150,
          'tempoMax': 190,
          'eras': ['80s', '00s'],
          'outside': false,
        },
        {
          'name': 'Older',
          'seeds': [
            {'id': 'ar-1', 'label': 'Helloween', 'art': null},
          ],
          'discovery': 2,
          'energy': 'Driving',
          'tempoMin': 150,
          'tempoMax': 190,
          'eras': ['80s'],
          'outside': false,
        },
      ]),
    });
    app.prefs = await SharedPreferences.getInstance();
    final dir = Directory.systemTemp.createTempSync('undertone-test');
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => dir.path,
        );
    await initCache();
  });

  setUp(() {
    asked.clear();
    _firstBatch = ['d', 'e'];
    _radioError = null;
    _top = [];
    _photo = null;
    app
      ..api = _server
      ..engine = _engine(const {'continuation', 'radio'})
      ..live = null;
  });

  testWidgets('a radio that runs out asks for more of itself', (tester) async {
    await _pump(tester, const SizedBox());
    await _playToTheEnd(tester, radio: _tuning);
    expect(_ids(), ['a', 'b', 'c', 'd', 'e']);
    expect(_asks('undertone/getContinuation'), isEmpty);
    final all = _asks('undertone/getRadio').single.queryParametersAll;
    expect(all['seed'], ['ar-1']);
    expect(all['era'], ['1980']);
    expect(all['discovery'], ['3']);
    expect(all['exclude'], ['a', 'b', 'c']);
  });

  testWidgets('more of a radio leaves out the last hundred songs of its '
      'queue at most', (tester) async {
    await _pump(tester, const SizedBox());
    final ids = [for (var i = 0; i < 130; i++) 'q$i'];
    unawaited(
      app.play(
        [for (final id in ids) Song.fromJson(_song(id))],
        index: ids.length - 1,
        radio: _tuning,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      _asks('undertone/getRadio').single.queryParametersAll['exclude'],
      ids.sublist(30),
    );
  });

  testWidgets('Start radio on a song asks the engine for its radio, the '
      'song leading', (tester) async {
    app.engine = _engine(const {'radio'}, discovery: 1);
    await _pump(tester, const SizedBox());
    unawaited(app.startRadio('f', 'Song f', first: Song.fromJson(_song('f'))));
    await tester.pumpAndSettle();
    expect(_asks('getSimilarSongs'), isEmpty);
    final all = _asks('undertone/getRadio').single.queryParametersAll;
    expect(all['seed'], ['f']);
    expect(all.containsKey('era'), isFalse);
    expect(all['discovery'], ['1']);
    expect(all.containsKey('exclude'), isFalse);
    expect(_ids(), ['f', 'd', 'e']);
    expect([for (final s in app.queue) s.context], [null, 'radio', 'radio']);
  });

  testWidgets('a radio started on an album asks for more of itself when it '
      'runs out', (tester) async {
    _firstBatch = ['m'];
    await _pump(tester, const SizedBox());
    unawaited(app.startRadio('al-2', 'Keeper'));
    await tester.pumpAndSettle();
    expect(_ids(), ['m', 'd', 'e']);
    expect(_asks('undertone/getContinuation'), isEmpty);
    final more = _asks('undertone/getRadio').last.queryParametersAll;
    expect(more['seed'], ['al-2']);
    expect(more['exclude'], ['m']);
    expect([for (final s in app.queue) s.context], everyElement('radio'));
  });

  testWidgets('Radio on an artist page asks the engine for the radio of '
      'that artist', (tester) async {
    await _pump(tester, const ArtistScreen('ar-1'));
    expect(tester.getSize(find.byType(PillButton)).width, lessThan(200));
    await tester.tap(find.text('Radio'));
    await tester.pumpAndSettle();
    expect(_asks('getSimilarSongs'), isEmpty);
    expect(_asks('undertone/getRadio').first.queryParametersAll['seed'], [
      'ar-1',
    ]);
    expect(app.from, 'Helloween radio');
    expect([for (final s in app.queue) s.context], everyElement('radio'));
  });

  testWidgets('a radio started while shuffle is on plays in the order of '
      'the engine', (tester) async {
    unawaited(app.player.setShuffleModeEnabled(true));
    addTearDown(() => unawaited(app.player.setShuffleModeEnabled(false)));
    await _pump(tester, const ArtistScreen('ar-1'));
    await tester.tap(find.text('Radio'));
    await tester.pumpAndSettle();
    expect(app.from, 'Helloween radio');
    expect(app.shuffle, isFalse);
  });

  testWidgets('an artist page lists its top songs and plays them from the one '
      'tapped', (tester) async {
    _top = ['t1', 't2', 't3'];
    await _pump(tester, const ArtistScreen('ar-1'));
    expect(_asks('getTopSongs').single.queryParameters['artist'], 'Helloween');
    expect(find.text('Top songs'), findsOneWidget);
    await tester.tap(find.text('Song t2'));
    // Its equalizer bars never settle.
    await tester.pump();
    expect(_ids().take(3), ['t1', 't2', 't3']);
    expect(app.current?.id, 't2');
  });

  testWidgets('an artist page without top songs has no such section', (
    tester,
  ) async {
    await _pump(tester, const ArtistScreen('ar-1'));
    expect(find.text('Albums'), findsOneWidget);
    expect(find.text('Top songs'), findsNothing);
  });

  testWidgets('an artist\'s photo fills the top of the page and folds into a '
      'bar with the name', (tester) async {
    _photo = 'ar-photo';
    _top = [for (var i = 0; i < 40; i++) 'p$i'];
    final file = cacheFile('covers', '${_server.base} ar-photo 1200');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(_pixel);
    tester.view.padding = const FakeViewPadding(top: 50);
    await _pump(tester, const ArtistScreen('ar-1'));
    await tester.runAsync(() => Future<void>.delayed(_diskTime));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();
    final header = find.byType(SliverPersistentHeader);
    double height() =>
        tester.renderObject<RenderSliver>(header).geometry!.paintExtent;
    expect(height(), 300);
    // The name on the photo and the one of the bar, which is hidden.
    expect(find.text('Helloween'), findsNWidgets(2));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(height(), 50 + 48);
    expect(tester.getTopLeft(find.byType(IconTap).first).dy, greaterThan(49));
  });

  testWidgets('a theme change repaints the photo header', (tester) async {
    _photo = 'ar-theme';
    final file = cacheFile('covers', '${_server.base} ar-theme 1200');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(_pixel);
    Future<Color?> name(Brightness brightness) async {
      await _pump(tester, const ArtistScreen('ar-1'), brightness);
      await tester.runAsync(() => Future<void>.delayed(_diskTime));
      await tester.pumpAndSettle();
      expect(find.byType(SliverPersistentHeader), findsOneWidget);
      return tester.widget<Text>(find.text('Helloween').first).style!.color;
    }

    expect(await name(Brightness.light), UT.lightTokens.tx);
    expect(await name(Brightness.dark), UT.darkTokens.tx);
  });

  testWidgets('an artist whose photo does not load has the plain header', (
    tester,
  ) async {
    _photo = 'ar-gone';
    await _pump(tester, const ArtistScreen('ar-1'));
    expect(find.byType(SliverPersistentHeader), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(_diskTime));
    await tester.pumpAndSettle();
    expect(find.byType(SliverPersistentHeader), findsNothing);
    expect(find.text('Helloween'), findsOneWidget);
    expect(find.text('0 albums'), findsOneWidget);
  });

  testWidgets('Radio on an artist page says why the engine gave no radio', (
    tester,
  ) async {
    _radioError = 'The radio is out';
    await _pump(tester, const ArtistScreen('ar-1'));
    await tester.tap(find.text('Radio'));
    await tester.pumpAndSettle();
    expect(find.text('The radio is out'), findsOneWidget);
  });

  testWidgets('without the engine\'s radio, Start radio asks for similar '
      'songs and its queue is continued as any other', (tester) async {
    app.engine = _engine(const {'continuation'});
    await _pump(tester, const SizedBox());
    unawaited(app.startRadio('al-2', 'Keeper'));
    await tester.pumpAndSettle();
    expect(_asks('getSimilarSongs').single.queryParameters['id'], 'al-2');
    expect(_asks('undertone/getRadio'), isEmpty);
    expect(_ids(), ['s', 'x']);
    expect(app.queue.first.context, isNull);
  });

  testWidgets('any other queue is continued as before', (tester) async {
    await _pump(tester, const SizedBox());
    await _playToTheEnd(tester);
    expect(_ids(), ['a', 'b', 'c', 'x']);
    expect(_asks('undertone/getRadio'), isEmpty);
  });

  testWidgets('a radio is left as it is by an engine without radios', (
    tester,
  ) async {
    app.engine = _engine(const {'continuation'});
    await _pump(tester, const SizedBox());
    await _playToTheEnd(tester, radio: _tuning);
    expect(_ids(), ['a', 'b', 'c']);
    expect(asked.where((u) => _method(u).startsWith('undertone/')), isEmpty);
  });

  testWidgets('the radio screen asks the engine for its radio', (tester) async {
    await _pump(tester, const RadioScreen());
    expect(find.text('Energy'), findsNothing);
    await tester.tap(find.text('Speed'));
    await tester.pumpAndSettle();
    expect(_asks('getSimilarSongs'), isEmpty);
    final all = _asks('undertone/getRadio').single.queryParametersAll;
    expect(all['seed'], ['ar-1', 'al-2']);
    expect(all['era'], ['1980', '2000']);
    expect(all['discovery'], ['4']);
    expect(all.containsKey('exclude'), isFalse);
    expect(_ids(), ['d', 'e']);
  });

  testWidgets('a radio saved before its level could be chosen follows the '
      'preference', (tester) async {
    app.engine = _engine(const {'radio'}, discovery: 0);
    await _pump(tester, const RadioScreen());
    await tester.tap(find.text('Older'));
    await tester.pumpAndSettle();
    final all = _asks('undertone/getRadio').single.queryParametersAll;
    expect(all['discovery'], ['0']);
  });

  testWidgets('a radio saved with its level shown keeps it', (tester) async {
    await _pump(tester, const RadioScreen());
    await tester.tap(find.text('Speed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    final saved = (jsonDecode(app.str('savedRadios', '[]')) as List).last;
    expect(saved['discovery'], 4);
    expect(saved['discoveryChosen'], isTrue);
  });

  testWidgets('the level shows only once a seed makes the engine\'s radio '
      'use it', (tester) async {
    await _pump(tester, const RadioScreen());
    expect(find.text('Discovery'), findsNothing);
    await tester.tap(find.text('Speed'));
    await tester.pumpAndSettle();
    expect(find.text('Discovery'), findsOneWidget);
  });

  testWidgets('without the engine\'s radio the screen asks for similar '
      'songs', (tester) async {
    app.engine = _engine(const {});
    await _pump(tester, const RadioScreen());
    expect(find.text('Discovery'), findsNothing);
    await tester.tap(find.text('Speed'));
    await tester.pumpAndSettle();
    expect(_asks('undertone/getRadio'), isEmpty);
    expect(_asks('getSimilarSongs').map((u) => u.queryParameters['id']), [
      'ar-1',
      'al-2',
    ]);
    expect(_ids(), ['s']);
  });
}
