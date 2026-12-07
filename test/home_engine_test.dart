import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subsonic_player/app.dart';
import 'package:subsonic_player/home.dart';
import 'package:subsonic_player/library.dart';
import 'package:subsonic_player/subsonic.dart';
import 'package:subsonic_player/theme.dart';
import 'package:subsonic_player/widgets.dart';

Json _ok(Json payload) => {
  'subsonic-response': {'status': 'ok', 'version': '1.16.1', ...payload},
};

Json _failed(String message) => {
  'subsonic-response': {
    'status': 'failed',
    'error': {'code': 0, 'message': message},
  },
};

Json _albums(List<Json> albums) => _ok({
  'albumList2': {'album': albums},
});

final _keeper = {'id': 'al-1', 'name': 'Keeper', 'artist': 'Helloween'};
final _walls = {
  'id': 'al-2',
  'name': 'Walls of Jericho',
  'artist': 'Helloween',
};

final _twoMixes = _ok({
  'mixes': {
    'mix': [
      {
        'id': 'daily-1',
        'name': 'Power Metal',
        'subtitle': 'Helloween, Gamma Ray, Stratovarius',
        'songCount': 2,
      },
      {
        'id': 'daily-2',
        'name': 'Jazzhop',
        'subtitle': 'Nujabes, BADBADNOTGOOD',
        'songCount': 1,
      },
    ],
  },
});

final _mix = _ok({
  'mix': {
    'id': 'daily-1',
    'name': 'Power Metal',
    'subtitle': 'Helloween, Gamma Ray, Stratovarius',
    'song': [
      {
        'id': 's1',
        'title': 'Eagle Fly Free',
        'artist': 'Helloween',
        'duration': 310,
        'undertone': {'reason': 'Similar to Gamma Ray', 'new': false},
      },
      {
        'id': 's2',
        'title': 'Rebellion in Dreamland',
        'artist': 'Gamma Ray',
        'duration': 530,
      },
    ],
  },
});

/// A server with the engine of step one; [answers] replace the engine's
/// default answers by method name. Every request lands in [asked].
final asked = <Uri>[];

Subsonic _server([Map<String, Json> answers = const {}]) => Subsonic(
  base: 'https://music.example.org',
  user: 'ann',
  password: 'sesame',
  client: MockClient((req) async {
    asked.add(req.url);
    final method = req.url.path
        .replaceFirst('/rest/', '')
        .replaceFirst(RegExp(r'\.view$'), '');
    final answer =
        answers[method] ??
        switch (method) {
          'getAlbumList2' => _albums([_keeper]),
          'getPlaylists' => _ok({
            'playlists': {'playlist': <Json>[]},
          }),
          'getArtists' => _ok({
            'artists': {'index': <Json>[]},
          }),
          'getInternetRadioStations' => _ok({
            'internetRadioStations': {'internetRadioStation': <Json>[]},
          }),
          'undertone/getMixes' => _twoMixes,
          'undertone/getMix' => _mix,
          'undertone/getRediscover' => _albums([_walls]),
          'undertone/setPreferences' => _ok({
            'preferences': {
              'enabled': true,
              'discovery': int.parse(req.url.queryParameters['discovery']!),
            },
          }),
          _ => _failed('Not found'),
        };
    return http.Response(jsonEncode(answer), 200);
  }),
);

Iterable<String> _methods() => asked.map(
  (u) => u.path.replaceFirst('/rest/', '').replaceFirst(RegExp(r'\.view$'), ''),
);

const _stepOne = {
  'mixes',
  'rediscover',
  'similarAlbums',
  'continuation',
  'preferences',
};

Engine _engine({int discovery = 2}) => Engine(
  _stepOne,
  EnginePrefs.fromJson({'enabled': true, 'discovery': discovery}),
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

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    app.prefs = await SharedPreferences.getInstance();
  });

  setUp(() {
    asked.clear();
    app
      ..api = _server()
      ..engine = _engine();
  });

  testWidgets('made for you lists the server\'s mixes', (tester) async {
    await _pump(tester, const HomeScreen());
    expect(find.text('Made for you'), findsOneWidget);
    expect(find.text('Power Metal'), findsOneWidget);
    expect(find.text('Helloween, Gamma Ray, Stratovarius'), findsOneWidget);
    expect(find.text('Jazzhop'), findsOneWidget);
    expect(find.text('Nujabes, BADBADNOTGOOD'), findsOneWidget);
    expect(find.text('DAILY MIX'), findsNWidgets(2));
    expect(find.text('01'), findsOneWidget);
    expect(find.text('02'), findsOneWidget);
  });

  testWidgets('no mixes hides the section', (tester) async {
    app.api = _server({
      'undertone/getMixes': _ok({
        'mixes': {'mix': <Json>[]},
      }),
    });
    await _pump(tester, const HomeScreen());
    expect(find.text('Made for you'), findsNothing);
    expect(find.text('Rediscover'), findsOneWidget);
  });

  testWidgets('a failing mixes call hides the section and shows no toast', (
    tester,
  ) async {
    app.api = _server({'undertone/getMixes': _failed('mixes broke')});
    await _pump(tester, const HomeScreen());
    expect(find.text('Made for you'), findsNothing);
    expect(find.text('mixes broke'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('opening a mix plays the server\'s songs', (tester) async {
    await _pump(tester, const HomeScreen());
    await tester.tap(find.text('Power Metal'));
    await tester.pumpAndSettle();
    expect(
      asked
          .where((u) => u.path.endsWith('/undertone/getMix.view'))
          .single
          .queryParameters['id'],
      'daily-1',
    );
    final first = tester.getTopLeft(find.text('Eagle Fly Free'));
    final second = tester.getTopLeft(find.text('Rebellion in Dreamland'));
    expect(first.dy, lessThan(second.dy));
    expect(find.text('Made for you · 2 songs · 14 min'), findsOneWidget);
    expect(find.text('Helloween, Gamma Ray, Stratovarius'), findsOneWidget);
  });

  testWidgets('rediscover lists the server\'s albums', (tester) async {
    await _pump(tester, const HomeScreen());
    expect(find.text('Rediscover'), findsOneWidget);
    expect(find.text('Walls of Jericho'), findsOneWidget);
  });

  testWidgets('rediscover is hidden when empty', (tester) async {
    app.api = _server({'undertone/getRediscover': _albums(const [])});
    await _pump(tester, const HomeScreen());
    expect(find.text('Rediscover'), findsNothing);
  });

  testWidgets('the discovery control shows and changes the engine\'s level', (
    tester,
  ) async {
    app.engine = _engine(discovery: 3);
    await _pump(tester, const HomeScreen());
    expect(find.text('Adventurous'), findsOneWidget);
    expect(find.text('50 % new to you'), findsOneWidget);
    final mixesBefore = _methods().where((m) => m == 'undertone/getMixes');
    expect(mixesBefore, hasLength(1));

    await tester.tap(_tap('Uncharted'));
    await tester.pumpAndSettle();
    final set = asked.singleWhere(
      (u) => u.path.endsWith('/undertone/setPreferences.view'),
    );
    expect(set.queryParameters['discovery'], '4');
    for (final key in [
      'enabled',
      'learnPlays',
      'learnSkips',
      'learnFavourites',
    ]) {
      expect(set.queryParameters.containsKey(key), isFalse, reason: key);
    }
    expect(app.engine!.prefs.discovery, 4);
    expect(find.text('75 % new to you'), findsOneWidget);
    expect(_methods().where((m) => m == 'undertone/getMixes'), hasLength(2));
    expect(app.prefs.getString('s.discovery'), isNull);
  });

  testWidgets('the library lists the server\'s mixes', (tester) async {
    await _pump(tester, const LibraryScreen());
    expect(find.text('Power Metal'), findsOneWidget);
    expect(
      find.text('Daily mix · Helloween, Gamma Ray, Stratovarius'),
      findsOneWidget,
    );
  });

  testWidgets('the library without the feature lists no mixes', (tester) async {
    app.engine = null;
    await _pump(tester, const LibraryScreen());
    expect(find.text('Keeper'), findsOneWidget);
    expect(find.text('Power Metal'), findsNothing);
    expect(_methods(), isNot(contains('undertone/getMixes')));
  });
}
