import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subsonic_player/app.dart';
import 'package:subsonic_player/cache.dart';
import 'package:subsonic_player/subsonic.dart';

// Apart from report_test.dart, and in this order: signing in or out stops
// the player, which waits for whatever an earlier test left it doing.

Json _ok([Json payload = const {}]) => {
  'subsonic-response': {'status': 'ok', 'version': '1.16.1', ...payload},
};

Json _failed(String message, int code) => {
  'subsonic-response': {
    'status': 'failed',
    'error': {'code': code, 'message': message},
  },
};

/// Every request a fake server got.
final asked = <Uri>[];

String _method(Uri u) =>
    u.path.replaceFirst('/rest/', '').replaceFirst(RegExp(r'\.view$'), '');

/// A server with an engine; an API key is the account of its tokenInfo
/// [names].
final _client = MockClient((req) async {
  asked.add(req.url);
  const names = {'KEY-A': 'ann', 'KEY-B': 'bob'};
  return http.Response(
    jsonEncode(switch (_method(req.url)) {
      'tokenInfo' => _ok({
        'tokenInfo': {'username': names[req.url.queryParameters['apiKey']]},
      }),
      'getOpenSubsonicExtensions' => _failed('Not found', 70),
      _ => _ok(),
    }),
    200,
  );
});

Subsonic _server(String user) => Subsonic(
  base: 'https://music.example.org',
  user: user,
  password: 'sesame',
  client: _client,
);

Iterable<Uri> _reports() =>
    asked.where((u) => _method(u) == 'undertone/reportPlay');

late Directory support;

File get _pending => File('${support.path}/pending-plays.jsonl');

File get _playing => File('${support.path}/playing.json');

List<String> _lines() =>
    _pending.existsSync() ? _pending.readAsLinesSync() : const [];

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    app.prefs = await SharedPreferences.getInstance();
    support = Directory.systemTemp.createTempSync('undertone-test');
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => support.path,
        );
    await initCache();
    await app.initOffline();
  });

  setUp(() {
    for (final f in [_pending, _playing]) {
      if (f.existsSync()) f.deleteSync();
    }
    asked.clear();
  });

  testWidgets('two API keys on one server keep their plays apart', (
    tester,
  ) async {
    await tester.runAsync(
      () => http.runWithClient(() async {
        expect(await app.connect('music.example.org', '', 'KEY-A'), isNull);
        expect(await app.connect('music.example.org', '', 'KEY-B'), isNull);
      }, () => _client),
    );
    await tester.pumpAndSettle();
    expect([for (final s in app.servers) s.apiKey], ['KEY-A', 'KEY-B']);
    final [a, b] = app.servers;
    asked.clear();
    app.queuePlay(a.id, 'song1', DateTime(2026, 12, 1), 60);
    await app.flushPlays(b);
    expect(_reports(), isEmpty);
    expect(_lines(), hasLength(1));
  });

  testWidgets('signing out forgets the plays of that account', (tester) async {
    final ann = _server('ann'), bob = _server('bob');
    app
      ..servers = [ann]
      ..api = ann
      ..engine = Engine(const {'preferences'}, EnginePrefs.fromJson(const {}))
      ..queue = [
        Song.fromJson({'id': 'a', 'title': 'A', 'duration': 200}),
      ]
      ..index = -1
      ..indexChanged(0)
      ..queuePlay(ann.id, 'x', DateTime(2026, 12, 1), 60)
      ..queuePlay(bob.id, 'y', DateTime(2026, 12, 1), 60)
      ..positionChanged(const Duration(seconds: 60));
    expect(_playing.existsSync(), isTrue);
    await tester.runAsync(app.signOut);
    await tester.pumpAndSettle();
    expect([for (final l in _lines()) jsonDecode(l)['server']], [bob.id]);
    expect(_reports(), isEmpty);
    expect(_playing.existsSync(), isFalse);
  });
}
