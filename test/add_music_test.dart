import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subsonic_player/album.dart';
import 'package:subsonic_player/app.dart';
import 'package:subsonic_player/search.dart';
import 'package:subsonic_player/subsonic.dart';
import 'package:subsonic_player/theme.dart';
import 'package:subsonic_player/widgets.dart';

Json _ok([Json payload = const {}]) => {
  'subsonic-response': {'status': 'ok', 'version': '1.16.1', ...payload},
};

Json _failed(int code, String message) => {
  'subsonic-response': {
    'status': 'failed',
    'error': {'code': code, 'message': message},
  },
};

Json _extensions(List<String> names, List<int> musicVersions) => _ok({
  'openSubsonicExtensions': [
    for (final n in names)
      {
        'name': n,
        'versions': n == 'streamlineMusic' ? musicVersions : [1],
      },
  ],
});

Json _artist({String state = 'none'}) => {
  'id': 'mbar-1',
  'name': 'BADBADNOTGOOD',
  'disambiguation': 'Canadian jazz band',
  'coverArt': 'mbar-1',
  'state': state,
};

Json _album({String state = 'none', String artistState = 'none'}) => {
  'id': 'mbal-2',
  'name': 'IV',
  'artist': 'BADBADNOTGOOD',
  'artistId': 'mbar-1',
  'artistState': artistState,
  'year': 2016,
  'albumType': 'album',
  'coverArt': 'mbal-2',
  'state': state,
};

Json _song({
  String state = 'none',
  String albumState = 'none',
  String artistState = 'none',
}) => {
  'id': 'mbtr-3',
  'title': 'Time Moves Slow',
  'duration': 290,
  'artist': 'BADBADNOTGOOD',
  'artistId': 'mbar-1',
  'artistState': artistState,
  'album': 'IV',
  'albumId': 'mbal-2',
  'albumState': albumState,
  'albumType': 'album',
  'year': 2016,
  'coverArt': 'mbal-2',
  'state': state,
};

Json _found({
  List<Json> artist = const [],
  List<Json> album = const [],
  List<Json> song = const [],
}) => _ok({
  'musicSearch': {
    if (artist.isNotEmpty) 'artist': artist,
    if (album.isNotEmpty) 'album': album,
    if (song.isNotEmpty) 'song': song,
  },
});

const _artistMbid = 'b1c2D3e4-0000-4000-8000-000000000001';
const _albumMbid = 'b1c2d3e4-0000-4000-8000-000000000002';

/// A server with a library of one song and, when [extensions] lists it,
/// the two Streamline methods.
class _Server {
  var extensions = ['formPost', 'streamlineMusic'];
  var musicVersions = [1];
  var featuresFail = false;
  var addCrashes = false;
  var knowsMusicBrainz = true;
  var artistName = 'Helloween';
  var genres = <String>[];
  final searches = <String>[];
  final genreSearches = <String>[];
  final adds = <Map<String, String>>[];
  final stateAsks = <Map<String, String>>[];
  Json Function() onState = () => _ok({'musicState': <String, String>{}});
  Future<Json> Function(String query) onSearch = (_) async =>
      _found(artist: [_artist()], album: [_album()], song: [_song()]);
  Future<Json> Function(String genre) onGenre = (_) async =>
      _found(album: [_album()]);
  Future<Json> Function(Map<String, String> params) onAdd = (_) async => _ok({
    'musicAdd': {'outcome': 'added'},
  });

  Subsonic get api => Subsonic(
    base: 'https://music.example.org',
    user: 'ann',
    password: 'sesame',
    client: MockClient((req) async {
      final method = req.url.path
          .replaceFirst('/rest/', '')
          .replaceFirst(RegExp(r'\.view$'), '');
      final Json answer;
      switch (method) {
        case 'getOpenSubsonicExtensions':
          answer = _extensions(extensions, musicVersions);
        case 'search3':
          answer = _ok({
            'searchResult3': {
              'song': [
                {
                  'id': 'tr-1',
                  'title': 'Library Song',
                  'artist': 'Helloween',
                  'album': 'Keeper',
                },
              ],
            },
          });
        case 'getArtist':
          answer = _ok({
            'artist': {
              'id': 'ar-1',
              'name': artistName,
              'musicBrainzId': knowsMusicBrainz ? _artistMbid : '',
              'album': [
                {'id': 'al-1', 'name': 'Keeper', 'artist': 'Helloween'},
              ],
            },
          });
        case 'getAlbum':
          answer = _ok({
            'album': {
              'id': 'al-1',
              'name': 'Keeper',
              'artist': artistName,
              'artistId': 'ar-1',
              'year': 1987,
              'musicBrainzId': knowsMusicBrainz ? _albumMbid : '',
              'song': [
                {'id': 'tr-1', 'title': 'Library Song', 'artist': 'Helloween'},
              ],
            },
          });
        case 'undertone/getFeatures':
          answer = featuresFail
              ? _failed(0, 'upstream too slow')
              : _ok({'features': <String>[]});
        case 'getGenres':
          answer = _ok({
            'genres': {
              'genre': [
                for (final g in genres)
                  {'value': g, 'albumCount': 1, 'songCount': 1},
              ],
            },
          });
        case 'getAlbumList2':
          answer = _ok({
            'albumList2': {
              'album': [
                {'id': 'al-1', 'name': 'Jazz Album', 'artist': 'Miles'},
              ],
            },
          });
        case 'streamline/searchMusic':
          final params = req.url.queryParameters;
          if (params['genre'] case final genre?) {
            genreSearches.add(genre);
            answer = await onGenre(genre);
          } else {
            final q = params['query']!;
            searches.add(q);
            answer = await onSearch(q);
          }
        case 'streamline/musicState':
          stateAsks.add(req.url.queryParameters);
          answer = onState();
        case 'streamline/addMusic':
          adds.add(req.url.queryParameters);
          if (addCrashes) return http.Response('internal error', 500);
          answer = await onAdd(req.url.queryParameters);
        default:
          answer = _failed(70, 'Not found');
      }
      return http.Response(jsonEncode(answer), 200);
    }),
  );
}

Future<void> _pump(
  WidgetTester tester,
  _Server server, [
  Widget page = const SearchScreen(),
]) async {
  app.api = server.api;
  await app.loadEngine();
  await tester.pumpWidget(
    MaterialApp(
      scaffoldMessengerKey: messengerKey,
      theme: buildTheme(Brightness.dark),
      home: Scaffold(body: page),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
}

Future<void> _wait(WidgetTester tester, int ms) =>
    tester.pump(Duration(milliseconds: ms));

/// Types [text] and waits until its outside answer is on screen.
Future<void> _searchFor(WidgetTester tester, String text) async {
  await _type(tester, text);
  await _wait(tester, 800);
  await tester.pump();
  await tester.pump();
}

Finder _inSheet(Finder f) =>
    find.descendant(of: find.byType(BottomSheet), matching: f);

Finder get _add => _inSheet(find.byType(PillButton));

double _addOpacity(WidgetTester tester) => tester
    .widget<Opacity>(find.descendant(of: _add, matching: find.byType(Opacity)))
    .opacity;

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    app.prefs = await SharedPreferences.getInstance();
  });

  setUp(() {
    app
      ..engine = null
      ..addsMusic = false;
  });

  group('capability', () {
    test('is read without an engine', () async {
      final server = _Server();
      final api = server.api;
      expect(await api.engine(), isNull);
      expect(api.addsMusic, isTrue);
    });

    test('is absent when the server does not announce it', () async {
      final server = _Server()..extensions = ['formPost'];
      final api = server.api;
      await api.engine();
      expect(api.addsMusic, isFalse);
    });

    test('goes with the engine, and without its recommendations', () async {
      final server = _Server()..extensions = ['undertone', 'streamlineMusic'];
      final api = server.api;
      expect((await api.engine())!.features, isEmpty);
      expect(api.addsMusic, isTrue);
    });

    test('loadEngine hands it to the app, engine or none', () async {
      app.api = (_Server()).api;
      await app.loadEngine();
      expect(app.addsMusic, isTrue);
      expect(app.engine, isNull);

      app.api = (_Server()..extensions = ['formPost']).api;
      await app.loadEngine();
      expect(app.addsMusic, isFalse);
    });

    test('loadEngine keeps it when the engine cannot answer', () async {
      app.api =
          (_Server()
                ..extensions = ['undertone', 'streamlineMusic']
                ..featuresFail = true)
              .api;
      await app.loadEngine();
      expect(app.addsMusic, isTrue);
    });

    test('a server switch does not carry it over', () async {
      app.api = (_Server()).api;
      await app.loadEngine();
      app.api =
          (_Server()
                ..extensions = ['undertone']
                ..featuresFail = true)
              .api;
      await app.loadEngine();
      expect(app.addsMusic, isFalse);
    });

    test('version 2 finds music by genre', () async {
      app.api = (_Server()).api;
      await app.loadEngine();
      expect(app.findsByGenre, isFalse);

      app.api = (_Server()..musicVersions = [1, 2]).api;
      await app.loadEngine();
      expect(app.findsByGenre, isTrue);
    });

    testWidgets('Discover follows it, not the engine feature outside', (
      tester,
    ) async {
      final server = _Server();
      await _pump(tester, server);
      expect(find.text('Discover'), findsOneWidget);

      app.addsMusic = false;
      app.engine = Engine({'outside'}, EnginePrefs.fromJson(const {}));
      app.notifyListeners();
      await tester.pump();
      expect(find.text('Discover'), findsNothing);
    });
  });

  group('the request', () {
    testWidgets('waits as long as the server may take', (tester) async {
      final api = Subsonic(
        base: 'https://music.example.org',
        user: 'ann',
        password: 'sesame',
        client: MockClient((_) async {
          await Future<void>.delayed(const Duration(seconds: 28));
          return http.Response(jsonEncode(_found(artist: [_artist()])), 200);
        }),
      );
      final r = api.searchMusic('bad');
      await tester.pump(const Duration(seconds: 29));
      expect((await r).artists.single.title, 'BADBADNOTGOOD');
    });

    test('the add call sends the ids of its level', () async {
      final server = _Server();
      final outcome = await server.api.addMusic(
        kind: 'track',
        id: 'mbtr-3',
        title: 'Time Moves Slow',
        artistId: 'mbar-1',
        artistName: 'BADBADNOTGOOD',
        albumId: 'mbal-2',
      );
      expect(outcome, 'added');
      expect(server.adds.single, containsPair('kind', 'track'));
      expect(server.adds.single, containsPair('albumId', 'mbal-2'));
      expect(server.adds.single, containsPair('artistName', 'BADBADNOTGOOD'));
    });
  });

  group('search', () {
    testWidgets('starts after 2 characters and a pause of 800 ms', (
      tester,
    ) async {
      final server = _Server();
      await _pump(tester, server);

      await _type(tester, 'b');
      await _wait(tester, 2000);
      expect(server.searches, isEmpty, reason: 'one character');

      await _type(tester, 'ba');
      await _wait(tester, 700);
      expect(server.searches, isEmpty, reason: 'still typing');
      await _wait(tester, 100);
      expect(server.searches, ['ba']);
      await tester.pumpAndSettle();
    });

    testWidgets('starts at once on submit', (tester) async {
      final server = _Server();
      await _pump(tester, server);
      await _type(tester, 'bad');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(server.searches, ['bad']);
      await tester.pumpAndSettle();
      expect(server.searches, ['bad'], reason: 'the pause adds no second one');
    });

    testWidgets('shows a spinner, then the section under the library', (
      tester,
    ) async {
      final answer = Completer<Json>();
      final server = _Server()..onSearch = (_) => answer.future;
      await _pump(tester, server);
      await _searchFor(tester, 'bad');
      expect(find.text('Library Song'), findsOneWidget);
      expect(find.text('Not in your library'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('BADBADNOTGOOD'), findsNothing);

      answer.complete(_found(artist: [_artist()], song: [_song()]));
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('BADBADNOTGOOD'), findsOneWidget);
      expect(find.text('Time Moves Slow'), findsOneWidget);
      expect(find.text('Track · BADBADNOTGOOD · IV'), findsOneWidget);
      expect(find.text('Artist · Canadian jazz band'), findsOneWidget);
      final library = tester.getTopLeft(find.text('Library Song')).dy;
      final outside = tester.getTopLeft(find.text('Not in your library')).dy;
      expect(library, lessThan(outside));
    });

    testWidgets('is absent on a server that cannot add', (tester) async {
      final server = _Server();
      await _pump(tester, server);
      app.addsMusic = false;
      await _searchFor(tester, 'bad');
      expect(server.searches, isEmpty);
      expect(find.text('Not in your library'), findsNothing);
    });

    testWidgets('"In my library" does not ask, Discover shows only outside', (
      tester,
    ) async {
      final server = _Server();
      await _pump(tester, server);
      await tester.tap(find.text('In my library'));
      await tester.pump();
      await _searchFor(tester, 'bad');
      expect(server.searches, isEmpty);

      await tester.tap(find.text('Discover'));
      await tester.pumpAndSettle();
      expect(server.searches, ['bad'], reason: 'asked on switching');
      expect(find.text('Library Song'), findsNothing);
      expect(find.text('Time Moves Slow'), findsOneWidget);
    });

    testWidgets('a late answer to an old query is dropped', (tester) async {
      final answers = <String, Completer<Json>>{
        'ab': Completer<Json>(),
        'abc': Completer<Json>(),
      };
      final server = _Server()..onSearch = (q) => answers[q]!.future;
      await _pump(tester, server);
      await _searchFor(tester, 'ab');
      await _type(tester, 'abc');
      await _wait(tester, 800);
      expect(server.searches, ['ab', 'abc']);

      answers['abc']!.complete(_found(artist: [_artist()]));
      await tester.pumpAndSettle();
      expect(find.text('BADBADNOTGOOD'), findsOneWidget);

      answers['ab']!.complete(_found(song: [_song()]));
      await tester.pumpAndSettle();
      expect(find.text('Time Moves Slow'), findsNothing);
      expect(find.text('BADBADNOTGOOD'), findsOneWidget);
    });

    testWidgets('busy asks again after 2 s while the query is the newest', (
      tester,
    ) async {
      var busy = true;
      final server = _Server()
        ..onSearch = (_) async => busy
            ? _ok({
                'musicSearch': {'busy': true},
              })
            : _found(artist: [_artist()]);
      await _pump(tester, server);
      await _searchFor(tester, 'bad');
      expect(server.searches, ['bad']);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await _wait(tester, 1900);
      expect(server.searches, ['bad']);
      await _wait(tester, 100);
      expect(server.searches, ['bad', 'bad']);

      busy = false;
      await _wait(tester, 2000);
      await tester.pumpAndSettle();
      expect(find.text('BADBADNOTGOOD'), findsOneWidget);
      expect(server.searches, ['bad', 'bad', 'bad']);
    });

    testWidgets('busy gives up when the query changed', (tester) async {
      final server = _Server()
        ..onSearch = (q) async => q == 'bad'
            ? _ok({
                'musicSearch': {'busy': true},
              })
            : _found(artist: [_artist()]);
      await _pump(tester, server);
      await _searchFor(tester, 'bad');
      await _type(tester, 'bada');
      await _wait(tester, 800);
      await _wait(tester, 5000);
      expect(server.searches, ['bad', 'bada']);
    });

    testWidgets('an error is said and the library stays', (tester) async {
      final server = _Server()
        ..onSearch = (_) async =>
            _failed(50, 'User is not authorized for the given operation');
      await _pump(tester, server);
      await _searchFor(tester, 'bad');
      expect(
        find.text('User is not authorized for the given operation'),
        findsOneWidget,
      );
      expect(find.text('Library Song'), findsOneWidget);
    });

    testWidgets('rows say what is already there', (tester) async {
      final server = _Server()
        ..onSearch = (_) async => _found(
          artist: [_artist(state: 'library')],
          album: [_album(state: 'requested')],
          song: [_song()],
        );
      await _pump(tester, server);
      await _searchFor(tester, 'bad');
      expect(find.text('In your library'), findsOneWidget);
      expect(find.text('Requested'), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
    });
  });

  group('a genre', () {
    Future<void> open(
      WidgetTester tester,
      _Server server, {
      String? scope,
    }) async {
      server.genres = ['Jazz'];
      await _pump(tester, server);
      if (scope != null) {
        await tester.tap(find.text(scope));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Jazz'));
      await tester.pumpAndSettle();
    }

    testWidgets('follows the scope', (tester) async {
      final server = _Server()..musicVersions = [1, 2];
      await open(tester, server, scope: 'In my library');
      expect(find.text('Jazz Album'), findsOneWidget);
      expect(find.text('IV'), findsNothing);
      expect(server.genreSearches, isEmpty);

      await tester.tap(find.text('Discover'));
      await tester.pumpAndSettle();
      expect(server.genreSearches, ['Jazz'], reason: 'asked on switching');
      expect(server.searches, isEmpty);
      expect(find.text('Jazz Album'), findsNothing);
      expect(find.text('IV'), findsOneWidget);

      await tester.tap(find.text('Everything'));
      await tester.pumpAndSettle();
      expect(server.genreSearches, ['Jazz'], reason: 'already answered');
      final library = tester.getTopLeft(find.text('Jazz Album')).dy;
      final heading = tester.getTopLeft(find.text('Not in your library')).dy;
      expect(library, lessThan(heading));
      expect(find.text('IV'), findsOneWidget);
    });

    testWidgets('leaves out what the library has', (tester) async {
      final server = _Server()
        ..musicVersions = [1, 2]
        ..onGenre = (_) async => _found(album: [_album(state: 'library')]);
      await open(tester, server, scope: 'Discover');
      expect(find.text('IV'), findsNothing);
      expect(
        find.text('Nothing outside your library in “Jazz”.'),
        findsOneWidget,
      );
    });

    testWidgets('asks again once something was added', (tester) async {
      final server = _Server()..musicVersions = [1, 2];
      await open(tester, server, scope: 'Discover');
      await tester.tap(find.text('IV'));
      await tester.pumpAndSettle();
      await tester.tap(_add);
      await tester.pumpAndSettle();
      expect(server.adds.single, containsPair('id', 'mbal-2'));
      expect(server.genreSearches, ['Jazz', 'Jazz']);
      expect(server.searches, isEmpty);
    });

    testWidgets('typing its name searches the text', (tester) async {
      final server = _Server()..musicVersions = [1, 2];
      await open(tester, server, scope: 'Discover');
      await _searchFor(tester, 'Jazz');
      await tester.pumpAndSettle();
      expect(server.searches, ['Jazz']);
      expect(find.text('Time Moves Slow'), findsOneWidget);
    });

    testWidgets('says so when the server cannot look outside by genre', (
      tester,
    ) async {
      final server = _Server();
      await open(tester, server, scope: 'Discover');
      const message = 'Your server can’t look for new music by genre yet.';
      expect(server.genreSearches, isEmpty);
      expect(find.text('Jazz Album'), findsNothing);
      expect(find.text(message), findsOneWidget);

      await tester.tap(find.text('Everything'));
      await tester.pumpAndSettle();
      expect(find.text('Jazz Album'), findsOneWidget);
      expect(find.text(message), findsNothing);
      expect(find.text('Not in your library'), findsNothing);
    });
  });

  group('the add sheet', () {
    Future<void> open(WidgetTester tester, _Server server, String row) async {
      await _pump(tester, server);
      await _searchFor(tester, 'bad');
      await tester.tap(find.text(row));
      await tester.pumpAndSettle();
    }

    testWidgets('offers track, album and artist from a track', (tester) async {
      await open(tester, _Server(), 'Time Moves Slow');
      expect(find.text('Add to Streamline'), findsOneWidget);
      expect(_inSheet(find.text('This track')), findsOneWidget);
      expect(_inSheet(find.text('The album')), findsOneWidget);
      expect(_inSheet(find.text('The artist')), findsOneWidget);
      expect(_inSheet(find.text('IV · 2016')), findsOneWidget);
      expect(
        _inSheet(find.text('BADBADNOTGOOD · albums, EPs and singles')),
        findsOneWidget,
      );
    });

    testWidgets('offers album and artist from an album', (tester) async {
      final server = _Server()
        ..onSearch = (_) async => _found(album: [_album()]);
      await open(tester, server, 'IV');
      expect(_inSheet(find.text('This track')), findsNothing);
      expect(_inSheet(find.text('The album')), findsOneWidget);
      expect(_inSheet(find.text('The artist')), findsOneWidget);
    });

    testWidgets('offers the artist alone from an artist', (tester) async {
      final server = _Server()
        ..onSearch = (_) async => _found(artist: [_artist()]);
      await open(tester, server, 'BADBADNOTGOOD');
      expect(_inSheet(find.text('This track')), findsNothing);
      expect(_inSheet(find.text('The album')), findsNothing);
      expect(_inSheet(find.text('The artist')), findsOneWidget);
    });

    testWidgets('starts on what was tapped, and adds it', (tester) async {
      final server = _Server();
      await open(tester, server, 'Time Moves Slow');
      await tester.tap(_add);
      await tester.pumpAndSettle();
      final sent = server.adds.single;
      for (final (k, v) in const [
        ('kind', 'track'),
        ('id', 'mbtr-3'),
        ('title', 'Time Moves Slow'),
        ('artistId', 'mbar-1'),
        ('artistName', 'BADBADNOTGOOD'),
        ('albumId', 'mbal-2'),
      ]) {
        expect(sent, containsPair(k, v));
      }
      expect(find.text('Add to Streamline'), findsNothing);
      expect(find.text('Added to Streamline'), findsOneWidget);
      expect(server.searches, ['bad', 'bad'], reason: 'the states are asked');
    });

    testWidgets('adds the level that was picked', (tester) async {
      final server = _Server();
      await open(tester, server, 'Time Moves Slow');
      await tester.tap(_inSheet(find.text('The artist')));
      await tester.pump();
      await tester.tap(_add);
      await tester.pumpAndSettle();
      expect(server.adds.single['kind'], 'artist');
      expect(server.adds.single['id'], 'mbar-1');
      expect(server.adds.single['title'], 'BADBADNOTGOOD');
      expect(server.adds.single.containsKey('albumId'), isFalse);

      server.adds.clear();
      await tester.pumpAndSettle(const Duration(seconds: 4));
      await tester.tap(find.text('Time Moves Slow'));
      await tester.pumpAndSettle();
      await tester.tap(_inSheet(find.text('The album')));
      await tester.pump();
      await tester.tap(_add);
      await tester.pumpAndSettle();
      expect(server.adds.single['kind'], 'album');
      expect(server.adds.single['id'], 'mbal-2');
      expect(server.adds.single['title'], 'IV');
      expect(server.adds.single['artistId'], 'mbar-1');
    });

    testWidgets('a level already there cannot be picked', (tester) async {
      final server = _Server()
        ..onSearch = (_) async => _found(
          song: [_song(albumState: 'requested', artistState: 'library')],
        );
      await open(tester, server, 'Time Moves Slow');
      await tester.tap(_inSheet(find.text('The album')));
      await tester.tap(_inSheet(find.text('The artist')));
      await tester.pump();
      await tester.tap(_add);
      await tester.pumpAndSettle();
      expect(server.adds.single['kind'], 'track');
    });

    testWidgets('starts on nothing when the tapped level is there', (
      tester,
    ) async {
      final server = _Server()
        ..onSearch = (_) async => _found(
          song: [_song(state: 'library', albumState: 'requested')],
        );
      await open(tester, server, 'Time Moves Slow');
      expect(_addOpacity(tester), lessThan(1));
      await tester.tap(_add);
      await tester.pumpAndSettle();
      expect(server.adds, isEmpty);

      await tester.tap(_inSheet(find.text('The artist')));
      await tester.pump();
      expect(_addOpacity(tester), 1);
      await tester.tap(_add);
      await tester.pumpAndSettle();
      expect(server.adds.single['kind'], 'artist');
    });

    testWidgets('the keyboard stays down once it closes', (tester) async {
      await open(tester, _Server(), 'Time Moves Slow');
      await tester.tap(_add);
      await tester.pumpAndSettle();
      expect(find.text('Add to Streamline'), findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('a row with everything there opens nothing', (tester) async {
      final server = _Server()
        ..onSearch = (_) async => _found(
          song: [
            _song(
              state: 'library',
              albumState: 'library',
              artistState: 'requested',
            ),
          ],
        );
      await open(tester, server, 'Time Moves Slow');
      expect(find.text('Add to Streamline'), findsNothing);
    });

    testWidgets('the button is off while the request runs', (tester) async {
      final answer = Completer<Json>();
      final server = _Server()..onAdd = (_) => answer.future;
      await open(tester, server, 'Time Moves Slow');
      await tester.tap(_add);
      await tester.pump();
      expect(tester.widget<PillButton>(_add).onTap, isNull);
      await tester.tap(_add);
      expect(server.adds, hasLength(1));

      answer.complete(
        _ok({
          'musicAdd': {'outcome': 'requested'},
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('Add to Streamline'), findsNothing);
      expect(find.text('Request sent'), findsOneWidget);
    });

    testWidgets('a failure keeps the sheet and gives the reason', (
      tester,
    ) async {
      final server = _Server()
        ..onAdd = (_) async =>
            _failed(0, 'Streamline could not take the request');
      await open(tester, server, 'Time Moves Slow');
      await tester.tap(_add);
      await tester.pumpAndSettle();
      expect(find.text('Add to Streamline'), findsOneWidget);
      expect(
        _inSheet(find.text('Streamline could not take the request')),
        findsOneWidget,
      );
      expect(tester.widget<PillButton>(_add).onTap, isNotNull);
    });

    testWidgets('a server that crashes may have saved the request', (
      tester,
    ) async {
      final server = _Server()..addCrashes = true;
      await open(tester, server, 'Time Moves Slow');
      await tester.tap(_add);
      await tester.pumpAndSettle();
      expect(
        _inSheet(
          find.text(
            'The server ran into a problem (HTTP 500). Your request may '
            'already be saved.',
          ),
        ),
        findsOneWidget,
      );
      expect(tester.widget<PillButton>(_add).onTap, isNotNull);
    });
  });

  group('a page of the library', () {
    Future<void> openMenu(WidgetTester tester, _Server server) async {
      await _pump(tester, server, const AlbumScreen('al-1'));
      await tester.tap(find.bySemanticsLabel('More options').first);
      await tester.pumpAndSettle();
    }

    testWidgets('an artist asks for the whole artist', (tester) async {
      final server = _Server();
      await _pump(tester, server, const ArtistScreen('ar-1'));
      await tester.tap(
        find.bySemanticsLabel('Add Helloween to Streamline').first,
      );
      await tester.pumpAndSettle();
      expect(_inSheet(find.text('The album')), findsNothing);
      expect(
        _inSheet(find.text('Helloween · albums, EPs and singles')),
        findsOneWidget,
      );
      await tester.tap(_add);
      await tester.pumpAndSettle();
      final sent = server.adds.single;
      expect(sent, containsPair('kind', 'artist'));
      expect(sent, containsPair('id', 'mbar-${_artistMbid.toLowerCase()}'));
      expect(sent, containsPair('title', 'Helloween'));
      expect(find.text('Added to Streamline'), findsOneWidget);
    });

    testWidgets('an album asks for the album or its artist', (tester) async {
      final server = _Server();
      await openMenu(tester, server);
      await tester.tap(_inSheet(find.text('Add to Streamline')));
      await tester.pumpAndSettle();
      expect(_inSheet(find.text('Keeper · 1987')), findsOneWidget);
      expect(_inSheet(find.text('The artist')), findsOneWidget);
      await tester.tap(_add);
      await tester.pumpAndSettle();
      final sent = server.adds.single;
      for (final (k, v) in [
        ('kind', 'album'),
        ('id', 'mbal-$_albumMbid'),
        ('title', 'Keeper'),
        ('artistId', 'mbar-${_artistMbid.toLowerCase()}'),
        ('artistName', 'Helloween'),
      ]) {
        expect(sent, containsPair(k, v));
      }
    });

    Json state(Map<String, String> s) => _ok({'musicState': s});

    testWidgets('an album already there leaves the artist', (tester) async {
      final server = _Server()
        ..musicVersions = [1, 3]
        ..onState = () => state({'artist': 'none', 'album': 'library'});
      await openMenu(tester, server);
      await tester.tap(_inSheet(find.text('Add to Streamline')));
      await tester.pumpAndSettle();
      final asked = server.stateAsks.single;
      expect(
        asked,
        containsPair('artistId', 'mbar-${_artistMbid.toLowerCase()}'),
      );
      expect(asked, containsPair('albumId', 'mbal-$_albumMbid'));
      expect(
        _inSheet(find.text('In your library · Keeper · 1987')),
        findsOneWidget,
      );
      expect(_addOpacity(tester), lessThan(1));
      await tester.tap(_inSheet(find.text('The artist')));
      await tester.pump();
      await tester.tap(_add);
      await tester.pumpAndSettle();
      expect(server.adds.single['kind'], 'artist');
    });

    testWidgets('an artist already followed cannot be asked for', (
      tester,
    ) async {
      final server = _Server()
        ..musicVersions = [1, 3]
        ..onState = () => state({'artist': 'library'});
      await _pump(tester, server, const ArtistScreen('ar-1'));
      await tester.tap(
        find.bySemanticsLabel('Add Helloween to Streamline').first,
      );
      await tester.pumpAndSettle();
      expect(server.stateAsks.single.containsKey('albumId'), isFalse);
      expect(
        _inSheet(find.text('Followed · Helloween · albums, EPs and singles')),
        findsOneWidget,
      );
      await tester.tap(_add);
      await tester.pumpAndSettle();
      expect(server.adds, isEmpty);
    });

    for (final (why, versions, asks) in [
      ('does not tell the states', [1, 2], 0),
      ('fails to tell them', [1, 3], 1),
    ]) {
      testWidgets('offers every level on a server that $why', (tester) async {
        final server = _Server()
          ..musicVersions = versions
          ..onState = () => _failed(0, 'upstream too slow');
        await openMenu(tester, server);
        await tester.tap(_inSheet(find.text('Add to Streamline')));
        await tester.pumpAndSettle();
        expect(server.stateAsks, hasLength(asks));
        await tester.tap(_add);
        await tester.pumpAndSettle();
        expect(server.adds.single['kind'], 'album');
      });
    }

    for (final (why, server) in [
      ('refuses compilations', () => _Server()..artistName = 'Various Artists'),
      ('cannot add', () => _Server()..extensions = ['formPost']),
      ('gives no MusicBrainz id', () => _Server()..knowsMusicBrainz = false),
    ]) {
      testWidgets('offers nothing on a server that $why', (tester) async {
        await _pump(tester, server(), const ArtistScreen('ar-1'));
        expect(find.text('Radio'), findsOneWidget);
        expect(find.byIcon(Icons.add_rounded), findsNothing);
        await openMenu(tester, server());
        expect(_inSheet(find.text('Share')), findsOneWidget);
        expect(_inSheet(find.text('Add to Streamline')), findsNothing);
      });
    }
  });
}
