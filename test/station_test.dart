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
import 'package:subsonic_player/radio.dart';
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
  await tester.pumpAndSettle();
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
}
