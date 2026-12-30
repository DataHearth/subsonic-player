import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

class SubsonicError implements Exception {
  SubsonicError(this.message, [this.code = 0]);
  final String message;
  final int code;
  @override
  String toString() => message;
}

/// The server could not be reached: it said nothing, which is not the same as
/// answering that something is missing.
class Unreachable extends SubsonicError {
  Unreachable(Object cause) : super('Can’t reach the server ($cause)');
}

/// The server failed while it handled the call: what was asked may be done.
class ServerFault extends SubsonicError {
  ServerFault(int status)
    : super('The server ran into a problem (HTTP $status).');
}

typedef Json = Map<String, dynamic>;

/// A hit of the search outside the library (Streamline's `streamlineMusic`):
/// an artist, an album or a song that may not be there. Each level it can be
/// added at has its own [state]: `none`, `requested` or `library`.
class Outside {
  Outside.artist(Json j)
    : kind = 'artist',
      id = j['id'] as String,
      title = j['name'] as String,
      sub = j['disambiguation'] as String? ?? '',
      coverArt = j['coverArt'] as String?,
      artistId = j['id'] as String,
      artist = j['name'] as String,
      artistState = j['state'] as String,
      state = j['state'] as String,
      album = null,
      albumId = null,
      albumState = 'none',
      year = null;

  Outside.album(Json j)
    : kind = 'album',
      id = j['id'] as String,
      title = j['name'] as String,
      sub = j['albumType'] as String? ?? 'album',
      coverArt = j['coverArt'] as String?,
      artistId = j['artistId'] as String,
      artist = j['artist'] as String,
      artistState = j['artistState'] as String,
      album = j['name'] as String,
      albumId = j['id'] as String,
      albumState = j['state'] as String,
      state = j['state'] as String,
      year = (j['year'] as num?)?.toInt();

  Outside.song(Json j)
    : kind = 'song',
      id = j['id'] as String,
      title = j['title'] as String,
      sub = j['albumType'] as String? ?? 'album',
      coverArt = j['coverArt'] as String?,
      artistId = j['artistId'] as String,
      artist = j['artist'] as String,
      artistState = j['artistState'] as String,
      album = j['album'] as String,
      albumId = j['albumId'] as String,
      albumState = j['albumState'] as String,
      state = j['state'] as String,
      year = (j['year'] as num?)?.toInt();

  /// 'artist', 'album' or 'song'.
  final String kind;

  /// The outside id of the hit itself.
  final String id, title;

  /// An artist's disambiguation, else the release type.
  final String sub;
  final String? coverArt;
  final String artistId, artist, artistState;
  final String? album, albumId;
  final String albumState;
  final int? year;

  /// The state of the hit itself.
  final String state;

  /// Whether some level of the hit can still be added.
  bool get addable =>
      state == 'none' ||
      (kind != 'artist' && albumState == 'none') ||
      artistState == 'none';
}

/// The answer to `streamline/searchMusic`; [busy] says Streamline is already
/// running as many searches as it allows.
class MusicSearch {
  MusicSearch(this.busy, this.artists, this.albums, this.songs);
  final bool busy;
  final List<Outside> artists, albums, songs;
}

List<T> _list<T>(Object? v, T Function(Json) f) => [
  for (final e in (v as List? ?? const [])) f(e as Json),
];

class Song {
  Song.fromJson(Json j, {this.context})
    : json = j,
      id = '${j['id']}',
      title = j['title'] as String? ?? '',
      artist = j['artist'] as String? ?? '',
      album = j['album'] as String? ?? '',
      albumId = j['albumId']?.toString(),
      artistId = j['artistId']?.toString(),
      coverArt = j['coverArt']?.toString(),
      duration = (j['duration'] as num?)?.toInt() ?? 0,
      track = (j['track'] as num?)?.toInt(),
      year = (j['year'] as num?)?.toInt(),
      suffix = j['suffix'] as String?,
      contentType = j['contentType'] as String?,
      bitRate = (j['bitRate'] as num?)?.toInt(),
      bitDepth = (j['bitDepth'] as num?)?.toInt(),
      samplingRate = (j['samplingRate'] as num?)?.toInt(),
      bpm = (j['bpm'] as num?)?.toInt(),
      genre = j['genre'] as String?,
      gain =
          (((j['replayGain'] as Json?)?['albumGain'] ??
                      (j['replayGain'] as Json?)?['trackGain'])
                  as num?)
              ?.toDouble(),
      starred = j['starred'] != null;

  /// What the server sent, kept so a downloaded song can be stored as is.
  final Json json;
  final String id, title, artist, album;
  final String? albumId, artistId, coverArt, suffix, contentType, genre;
  final int duration;
  final int? track, year, bitRate, bitDepth, samplingRate;

  /// OpenSubsonic only, and only when the file is tagged; 0 means unknown.
  final int? bpm;

  /// ReplayGain in dB (OpenSubsonic), the album's or else the track's.
  final double? gain;
  bool starred;

  /// What of the engine's recommended this song: `mix`, `continuation` or
  /// `radio`. Null when the user chose it.
  final String? context;

  /// Why the engine recommended this song ("Similar to Helloween").
  String? get reason => (json['undertone'] as Json?)?['reason'] as String?;

  /// The engine says the user has never played this song.
  bool get isNew => (json['undertone'] as Json?)?['new'] == true;

  /// "FLAC 16/44.1", "MP3 320", as shown in the canvas' format chips.
  String get format {
    final s = (suffix ?? '').toUpperCase();
    if (bitDepth != null && samplingRate != null && bitDepth! > 0) {
      final khz = samplingRate! / 1000;
      final k = khz == khz.roundToDouble() ? '${khz.round()}' : '$khz';
      return '$s $bitDepth/$k';
    }
    return bitRate != null ? '$s $bitRate' : s;
  }
}

/// The id Streamline takes for something of the library by [artist], or null
/// when the server gives no MusicBrainz id for it. Compilations have none:
/// MusicBrainz files them under "Various Artists", which Streamline refuses.
String? _outsideId(String kind, Object? mbid, Object? artist) =>
    mbid is String && mbid.isNotEmpty && artist != 'Various Artists'
    ? '$kind-${mbid.toLowerCase()}'
    : null;

class Album {
  Album.fromJson(Json j)
    : json = j,
      id = '${j['id']}',
      name = (j['name'] ?? j['title'] ?? j['album']) as String? ?? '',
      artist = j['artist'] as String? ?? '',
      artistId = j['artistId']?.toString(),
      outsideId = _outsideId('mbal', j['musicBrainzId'], j['artist']),
      coverArt = j['coverArt']?.toString(),
      songCount = (j['songCount'] as num?)?.toInt() ?? 0,
      duration = (j['duration'] as num?)?.toInt() ?? 0,
      year = (j['year'] as num?)?.toInt(),
      genre = j['genre'] as String?,
      created = DateTime.tryParse(j['created'] as String? ?? ''),
      played = DateTime.tryParse(j['played'] as String? ?? ''),
      starred = j['starred'] != null,
      songs = _list(j['song'], Song.fromJson);

  final Json json;
  final String id, name, artist;
  final String? artistId, outsideId, coverArt, genre;
  final int songCount, duration;
  final int? year;
  final DateTime? created, played;
  bool starred;
  final List<Song> songs;
}

class Artist {
  Artist.fromJson(Json j)
    : id = '${j['id']}',
      name = j['name'] as String? ?? '',
      outsideId = _outsideId('mbar', j['musicBrainzId'], j['name']),
      coverArt = j['coverArt']?.toString(),
      albumCount = (j['albumCount'] as num?)?.toInt() ?? 0,
      starred = j['starred'] != null,
      albums = _list(j['album'], Album.fromJson);

  final String id, name;
  final String? outsideId, coverArt;
  final int albumCount;
  bool starred;
  final List<Album> albums;
}

class Playlist {
  Playlist.fromJson(Json j)
    : json = j,
      id = '${j['id']}',
      name = j['name'] as String? ?? '',
      owner = j['owner'] as String?,
      comment = j['comment'] as String?,
      coverArt = j['coverArt']?.toString(),
      songCount = (j['songCount'] as num?)?.toInt() ?? 0,
      duration = (j['duration'] as num?)?.toInt() ?? 0,
      songs = _list(j['entry'], Song.fromJson);

  final Json json;
  final String id, name;
  final String? owner, comment, coverArt;
  final int songCount, duration;
  final List<Song> songs;
}

class Station {
  Station.fromJson(Json j)
    : id = '${j['id']}',
      name = j['name'] as String? ?? '',
      streamUrl = j['streamUrl'] as String? ?? '',
      homePageUrl = j['homePageUrl'] as String?;

  final String id, name, streamUrl;
  final String? homePageUrl;
}

class Genre {
  Genre.fromJson(Json j)
    : name = j['value'] as String? ?? '',
      albumCount = (j['albumCount'] as num?)?.toInt() ?? 0,
      songCount = (j['songCount'] as num?)?.toInt() ?? 0;

  final String name;
  final int albumCount, songCount;
}

class LyricLine {
  LyricLine(this.start, this.text);

  /// Null when the lyrics are not time-synced.
  final Duration? start;
  final String text;
}

/// A user's recommendation preferences, kept by the Undertone engine.
class EnginePrefs {
  EnginePrefs.fromJson(Json j)
    : enabled = j['enabled'] as bool? ?? true,
      learnPlays = j['learnPlays'] as bool? ?? true,
      learnSkips = j['learnSkips'] as bool? ?? true,
      learnFavourites = j['learnFavourites'] as bool? ?? true,
      discovery = (j['discovery'] as num?)?.toInt() ?? 2;

  final bool enabled, learnPlays, learnSkips, learnFavourites;

  /// 0 to 4: the share of songs never played, from about 5 % to 75 %.
  final int discovery;
}

/// An Undertone engine in front of the Subsonic server.
class Engine {
  Engine(this.features, this.prefs);
  final Set<String> features;
  final EnginePrefs prefs;
}

/// What a radio of the engine is made from: [seeds] are song, album or
/// artist ids, [eras] the first years of the decades to stay within,
/// [discovery] goes from 0 to 4.
typedef RadioTuning = ({List<String> seeds, List<int> eras, int discovery});

/// One of the engine's mixes.
class ServerMix {
  ServerMix.fromJson(Json j)
    : id = '${j['id']}',
      kind = j['kind'] as String? ?? 'daily',
      name = j['name'] as String? ?? '',
      subtitle = j['subtitle'] as String? ?? '',
      coverArt = j['coverArt']?.toString(),
      songCount =
          (j['songCount'] as num?)?.toInt() ??
          (j['song'] as List?)?.length ??
          0;

  final String id, name, subtitle;

  /// `daily`, a numbered mix, or `listening`, a mix of the user's own plays
  /// with a fixed name.
  final String kind;
  final String? coverArt;
  final int songCount;
}

class SearchResult {
  SearchResult(this.artists, this.albums, this.songs);
  final List<Artist> artists;
  final List<Album> albums;
  final List<Song> songs;
  bool get isEmpty => artists.isEmpty && albums.isEmpty && songs.isEmpty;
}

/// Subsonic REST client (API 1.16.1, with the OpenSubsonic additions it can
/// use). Three ways to authenticate, the first that is set wins: [apiKey]
/// (OpenSubsonic), [salt] + [token], then the legacy clear [password].
class Subsonic {
  Subsonic({
    required String base,
    this.user = '',
    this.salt,
    this.token,
    this.password,
    this.apiKey,
    http.Client? client,
  }) : base = base.trim().replaceAll(RegExp(r'/+$'), ''),
       _http = client ?? http.Client();

  factory Subsonic.login(
    String base,
    String user,
    String secret, {
    bool legacy = false,
  }) {
    if (user.trim().isEmpty) return Subsonic(base: base, apiKey: secret);
    if (legacy) {
      return Subsonic(base: base, user: user.trim(), password: secret);
    }
    final salt = [
      for (var i = 0; i < 12; i++)
        Random.secure().nextInt(36).toRadixString(36),
    ].join();
    return Subsonic(
      base: base,
      user: user.trim(),
      salt: salt,
      token: md5.convert(utf8.encode(secret + salt)).toString(),
    );
  }

  final String base, user;
  final String? salt, token, password, apiKey;
  final http.Client _http;

  /// Tells one saved server from another.
  String get id => '$user@$base';

  /// Where the answers asked with `kept` stay between two runs of the app;
  /// null keeps nothing.
  Directory? keep;

  /// Called when the server no longer says what a kept answer said, or can't
  /// be reached to tell: whoever shows the kept answer asks again.
  void Function()? onFresh;

  /// Prefix of the files this server leaves in [keep].
  String get keptPrefix => md5.convert(utf8.encode(id)).toString();
  final _checked = <String>{};
  final _checking = <String, Future<Json>>{};
  final _replaced = <String, int>{};

  Json toJson() => {
    'base': base,
    'user': user,
    'salt': ?salt,
    'token': ?token,
    'password': ?password,
    'apiKey': ?apiKey,
  };

  factory Subsonic.fromJson(Json j) => Subsonic(
    base: j['base'] as String,
    user: j['user'] as String? ?? '',
    salt: j['salt'] as String?,
    token: j['token'] as String?,
    password: j['password'] as String?,
    apiKey: j['apiKey'] as String?,
  );

  Uri uri(String method, [Map<String, Object?> params = const {}]) {
    final q = <String, dynamic>{
      'v': '1.16.1',
      'c': 'undertone',
      'f': 'json',
      if (apiKey != null)
        'apiKey': apiKey
      else ...{
        'u': user,
        if (token != null) ...{
          't': token,
          's': salt,
        } else
          'p':
              'enc:${utf8.encode(password ?? '').map((b) => b.toRadixString(16).padLeft(2, '0')).join()}',
      },
      for (final e in params.entries)
        if (e.value != null)
          e.key: e.value is Iterable
              ? [for (final v in e.value as Iterable) '$v']
              : '${e.value}',
    };
    return Uri.parse('$base/rest/$method.view').replace(queryParameters: q);
  }

  /// With [kept], the first call of a run answers at once with what the
  /// server said last time and asks the server behind it; [onFresh] tells
  /// when that changed something. Later calls ask the server as usual.
  Future<Json> call(
    String method, [
    Map<String, Object?> params = const {},
    bool kept = false,
  ]) {
    final slot = kept ? _kept(method, params) : null;
    if (slot == null) return _ask(method, params);
    final (key, file) = slot;
    final checking = _checking[key];
    if (checking != null) return checking;
    final replaced = _replaced[key];
    String? old;
    Json? was;
    try {
      old = file.readAsStringSync();
      was = jsonDecode(old) as Json;
    } on Exception {
      // Nothing kept yet, or a file cut short: the server answers.
    }
    Future<Json> ask({required bool behind}) async {
      // A random pick differs every time: the next run shows the new one.
      final tell = behind && params['type'] != 'random';
      final Json r;
      try {
        r = await _ask(method, params);
      } on SubsonicError {
        if (tell) onFresh?.call();
        rethrow;
      }
      // A change made while this was on its way kept the newer answer.
      if (_replaced[key] != replaced) return r;
      final now = jsonEncode(r);
      if (now != old) {
        file.writeAsStringSync(now);
        if (tell) onFresh?.call();
      }
      return r;
    }

    if (was == null || !_checked.add(key)) return ask(behind: false);
    // Whoever asks again because of [onFresh] gets this answer, not a
    // second request.
    final f = _checking[key] = ask(behind: true);
    f.ignore();
    unawaited(
      f
          .whenComplete(
            () =>
                Timer(const Duration(seconds: 5), () => _checking.remove(key)),
          )
          .then((_) {}, onError: (_) {}),
    );
    return Future.value(was);
  }

  /// The key starts with [method] and a space; see [_forgetEngineAnswers].
  (String, File)? _kept(String method, Map<String, Object?> params) {
    final dir = keep;
    if (dir == null) return null;
    final key = '$method $params';
    final name = md5.convert(utf8.encode(key));
    return (key, File('${dir.path}/$keptPrefix-$name.json'));
  }

  /// The engine makes its answers from the preferences: after a change, the
  /// next ask of this run goes to the server instead of returning a check
  /// made before it, and that check keeps nothing when it lands.
  void _forgetEngineAnswers() {
    for (final key in [..._checking.keys]) {
      if (key.startsWith('undertone/') &&
          !key.startsWith('undertone/getFeatures ')) {
        _checking.remove(key);
        _replaced.update(key, (n) => n + 1, ifAbsent: () => 1);
      }
    }
  }

  void _forgetKept(String method, Map<String, Object?> params) {
    final file = _kept(method, params)?.$2;
    if (file != null && file.existsSync()) file.deleteSync();
  }

  /// Makes [answer] what a kept [method] answers from now on, for a call
  /// that changed it on the server.
  void _replaceKept(String method, Map<String, Object?> params, Json answer) {
    final slot = _kept(method, params);
    if (slot == null) return;
    final (key, file) = slot;
    _replaced.update(key, (n) => n + 1, ifAbsent: () => 1);
    _checking.remove(key);
    file.writeAsStringSync(jsonEncode(answer));
  }

  static const _patience = Duration(seconds: 20);

  /// Streamline gives a guest call 30 s, and a search outside the library
  /// can take most of it.
  static const _musicPatience = Duration(seconds: 35);

  Future<Json> _ask(
    String method,
    Map<String, Object?> params, [
    Duration patience = _patience,
  ]) async {
    final http.Response res;
    try {
      res = await _http.get(uri(method, params)).timeout(patience);
    } on TimeoutException {
      throw Unreachable('no answer after ${patience.inSeconds} s');
    } on http.ClientException catch (e) {
      // Its toString adds the request's URL, which carries the credentials,
      // and this text is shown on screen.
      throw Unreachable(e.message);
    } on Exception catch (e) {
      throw Unreachable(e);
    }
    // A gateway in front of a server that is down or restarting answers for
    // it, sometimes in a Subsonic envelope (an Undertone engine whose upstream
    // is down): the server itself said nothing.
    if (const {502, 503, 504}.contains(res.statusCode)) {
      throw Unreachable('HTTP ${res.statusCode}');
    }
    final Object? body;
    try {
      body = jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      if (res.statusCode >= 500) throw ServerFault(res.statusCode);
      throw SubsonicError(
        'This address doesn’t answer like a Subsonic server (HTTP ${res.statusCode}).',
      );
    }
    final r = body is Json ? body['subsonic-response'] : null;
    if (r is! Json) throw SubsonicError('Unexpected answer from the server.');
    if (r['status'] != 'ok') {
      final e = r['error'] as Json? ?? const {};
      throw SubsonicError(
        e['message'] as String? ?? 'Server error',
        (e['code'] as num?)?.toInt() ?? 0,
      );
    }
    return r;
  }

  String coverUrl(String? id, [int size = 300]) =>
      id == null ? '' : uri('getCoverArt', {'id': id, 'size': size}).toString();

  /// [maxBitRate] 0 or null asks for the original file.
  String streamUrl(String id, {String? format, int? maxBitRate}) => uri(
    'stream',
    {'id': id, 'format': format, 'maxBitRate': maxBitRate},
  ).toString();

  Future<void> ping() => call('ping');

  /// This login with the user name of its API key (OpenSubsonic
  /// `tokenInfo`), so that two keys on one server are two accounts: [id]
  /// tells them apart. As it is when the server cannot say.
  Future<Subsonic> identified() async {
    final key = apiKey;
    if (key == null || user.isNotEmpty) return this;
    try {
      final name =
          ((await call('tokenInfo'))['tokenInfo'] as Json?)?['username']
              as String?;
      if (name == null || name.isEmpty) return this;
      return Subsonic(base: base, user: name, apiKey: key, client: _http);
    } on SubsonicError {
      return this;
    }
  }

  /// Admin accounts only; the others get an error.
  Future<void> startScan() => call('startScan');

  /// A public link to a song, album or playlist, if the server allows shares.
  Future<String> share(String id) async {
    final shares =
        ((await call('createShare', {'id': id}))['shares'] as Json?)?['share']
            as List?;
    final url = (shares?.firstOrNull as Json?)?['url'] as String?;
    if (url == null) throw SubsonicError('The server made no share link.');
    return url;
  }

  /// [type]: newest, recent, frequent, random, alphabeticalByName,
  /// alphabeticalByArtist, starred, byYear, byGenre.
  Future<List<Album>> albums(
    String type, {
    int size = 50,
    int offset = 0,
    String? genre,
    int? fromYear,
    int? toYear,
    bool kept = false,
  }) async => _list(
    ((await call('getAlbumList2', {
          'type': type,
          'size': size,
          'offset': offset,
          'genre': genre,
          'fromYear': fromYear,
          'toYear': toYear,
        }, kept))['albumList2']
        as Json?)?['album'],
    Album.fromJson,
  );

  Future<Album> album(String id) async =>
      Album.fromJson((await call('getAlbum', {'id': id}))['album'] as Json);

  Future<List<Artist>> artists({bool kept = false}) async => [
    for (final i
        in ((await call('getArtists', const {}, kept))['artists']
                    as Json?)?['index']
                as List? ??
            const [])
      ..._list((i as Json)['artist'], Artist.fromJson),
  ];

  Future<Artist> artist(String id) async =>
      Artist.fromJson((await call('getArtist', {'id': id}))['artist'] as Json);

  Future<List<Playlist>> playlists({bool kept = false}) async => _list(
    ((await call('getPlaylists', const {}, kept))['playlists']
        as Json?)?['playlist'],
    Playlist.fromJson,
  );

  Future<Playlist> playlist(String id) async => Playlist.fromJson(
    (await call('getPlaylist', {'id': id}))['playlist'] as Json,
  );

  Future<void> createPlaylist(String name, [List<String> songIds = const []]) =>
      call('createPlaylist', {'name': name, 'songId': songIds});

  Future<void> addToPlaylist(String playlistId, List<String> songIds) => call(
    'updatePlaylist',
    {'playlistId': playlistId, 'songIdToAdd': songIds},
  );

  Future<void> deletePlaylist(String id) => call('deletePlaylist', {'id': id});

  Future<SearchResult> starred() async {
    final r = (await call('getStarred2'))['starred2'] as Json? ?? const {};
    return SearchResult(
      _list(r['artist'], Artist.fromJson),
      _list(r['album'], Album.fromJson),
      _list(r['song'], Song.fromJson),
    );
  }

  Future<void> star({
    String? id,
    String? albumId,
    String? artistId,
    bool on = true,
  }) => call(on ? 'star' : 'unstar', {
    'id': id,
    'albumId': albumId,
    'artistId': artistId,
  });

  Future<SearchResult> search(String query, {int count = 20}) async {
    final r =
        (await call('search3', {
              'query': query,
              'artistCount': count,
              'albumCount': count,
              'songCount': count,
            }))['searchResult3']
            as Json? ??
        const {};
    return SearchResult(
      _list(r['artist'], Artist.fromJson),
      _list(r['album'], Album.fromJson),
      _list(r['song'], Song.fromJson),
    );
  }

  /// Artists, albums and songs of MusicBrainz that Streamline can add.
  Future<MusicSearch> searchMusic(String query) =>
      _searchMusic({'query': query});

  /// Albums of [genre] that Streamline can add; needs [findsByGenre].
  Future<MusicSearch> searchMusicByGenre(String genre) =>
      _searchMusic({'genre': genre});

  Future<MusicSearch> _searchMusic(Map<String, String> params) async {
    final r =
        (await _ask(
              'streamline/searchMusic',
              params,
              _musicPatience,
            ))['musicSearch']
            as Json? ??
        const {};
    return MusicSearch(
      r['busy'] == true,
      _list(r['artist'], Outside.artist),
      _list(r['album'], Outside.album),
      _list(r['song'], Outside.song),
    );
  }

  /// Adds the artist, album or song [id] (an outside id) to Streamline, or
  /// asks for it when the account may only ask: `added` or `requested`. An
  /// album needs [artistId] and [artistName], a song [albumId] as well.
  Future<String> addMusic({
    required String kind,
    required String id,
    required String title,
    String? artistId,
    String? artistName,
    String? albumId,
  }) async =>
      ((await _ask('streamline/addMusic', {
                'kind': kind,
                'id': id,
                'title': title,
                'artistId': artistId,
                'artistName': artistName,
                'albumId': albumId,
              }, _musicPatience))['musicAdd']
              as Json)['outcome']
          as String;

  /// What Streamline already has of an artist and an album (outside ids), as
  /// [Outside.state] says it. All `none` when the server cannot tell: asking
  /// again for something it has changes nothing.
  Future<({String artist, String album})> musicState(
    String artistId, [
    String? albumId,
  ]) async {
    Json? r;
    if (tellsMusicState) {
      try {
        r =
            (await call('streamline/musicState', {
                  'artistId': artistId,
                  'albumId': albumId,
                }))['musicState']
                as Json?;
      } on SubsonicError {
        // Said by the add itself if it matters.
      }
    }
    return (
      artist: r?['artist'] as String? ?? 'none',
      album: r?['album'] as String? ?? 'none',
    );
  }

  Future<List<Genre>> genres({bool kept = false}) async => _list(
    ((await call('getGenres', const {}, kept))['genres'] as Json?)?['genre'],
    Genre.fromJson,
  );

  Future<List<Song>> randomSongs({
    int size = 50,
    String? genre,
    int? fromYear,
    int? toYear,
  }) async => _list(
    ((await call('getRandomSongs', {
          'size': size,
          'genre': genre,
          'fromYear': fromYear,
          'toYear': toYear,
        }))['randomSongs']
        as Json?)?['song'],
    Song.fromJson,
  );

  /// [id] is a song, album or artist id.
  Future<List<Song>> similarSongs(String id, {int count = 50}) async => _list(
    ((await call('getSimilarSongs', {'id': id, 'count': count}))['similarSongs']
        as Json?)?['song'],
    Song.fromJson,
  );

  /// The most played songs of the artist named [artist], best first.
  Future<List<Song>> topSongs(String artist, {int count = 5}) async => _list(
    ((await call('getTopSongs', {'artist': artist, 'count': count}))['topSongs']
        as Json?)?['song'],
    Song.fromJson,
  );

  Future<List<Station>> stations({bool kept = false}) async => _list(
    ((await call(
          'getInternetRadioStations',
          const {},
          kept,
        ))['internetRadioStations']
        as Json?)?['internetRadioStation'],
    Station.fromJson,
  );

  Future<void> createStation(String name, String streamUrl) => call(
    'createInternetRadioStation',
    {'name': name, 'streamUrl': streamUrl},
  );

  Future<void> deleteStation(String id) =>
      call('deleteInternetRadioStation', {'id': id});

  Future<void> scrobble(String id, {bool submission = true}) =>
      call('scrobble', {'id': id, 'submission': submission});

  /// OpenSubsonic `getLyricsBySongId`, synced lines first; empty when the
  /// server has none or does not implement the extension.
  Future<List<LyricLine>> lyrics(String songId) async {
    try {
      final all =
          ((await call('getLyricsBySongId', {'id': songId}))['lyricsList']
                  as Json?)?['structuredLyrics']
              as List? ??
          const [];
      if (all.isEmpty) return const [];
      final best =
          all.cast<Json>().where((l) => l['synced'] == true).firstOrNull ??
          all.first as Json;
      final synced = best['synced'] == true;
      return [
        for (final l in best['line'] as List? ?? const [])
          LyricLine(
            synced
                ? Duration(
                    milliseconds: ((l as Json)['start'] as num?)?.toInt() ?? 0,
                  )
                : null,
            (l as Json)['value'] as String? ?? '',
          ),
      ];
    } on SubsonicError {
      return const [];
    }
  }

  /// Whether the last [engine] check found the `streamlineMusic` extension,
  /// which is announced whether or not an engine fronts the server.
  bool addsMusic = false;

  /// Whether that extension also searches by genre, from its version 2.
  bool findsByGenre = false;

  /// Whether it answers [musicState], from its version 3.
  bool tellsMusicState = false;

  /// The Undertone engine fronting this server, or null when there is none.
  /// Throws [Unreachable] when the server cannot be asked and nothing was
  /// kept, or when the engine cannot answer for now.
  Future<Engine?> engine() async {
    final Json extensions;
    try {
      extensions = await call('getOpenSubsonicExtensions', const {}, true);
    } on Unreachable {
      rethrow;
    } on SubsonicError {
      // Also how a kept answer from an engine removed since learns it is
      // gone: without this the next run would show that engine again.
      for (final method in const [
        'getOpenSubsonicExtensions',
        'undertone/getFeatures',
        'undertone/getPreferences',
      ]) {
        _forgetKept(method, const {});
      }
      addsMusic = findsByGenre = tellsMusicState = false;
      return null;
    }
    final versions = {
      for (final e in extensions['openSubsonicExtensions'] as List? ?? const [])
        (e as Json)['name']: e['versions'] as List? ?? const [],
    };
    addsMusic = versions.containsKey('streamlineMusic');
    findsByGenre = versions['streamlineMusic']?.contains(2) ?? false;
    tellsMusicState = versions['streamlineMusic']?.contains(3) ?? false;
    if (!versions.containsKey('undertone')) return null;
    try {
      final features = {
        for (final f
            in (await call('undertone/getFeatures', const {}, true))['features']
                    as List? ??
                const [])
          '$f',
      };
      return Engine(
        features,
        EnginePrefs.fromJson(
          features.contains('preferences')
              ? (await call(
                          'undertone/getPreferences',
                          const {},
                          true,
                        ))['preferences']
                        as Json? ??
                    const {}
              : const {},
        ),
      );
    } on Unreachable {
      rethrow;
    } on SubsonicError catch (e) {
      // Code 0 is how the engine says its upstream was too slow to check
      // the credentials: it is there, it cannot answer now.
      if (e.code == 0) throw Unreachable(e);
      return null;
    }
  }

  Future<List<ServerMix>> mixes() async => _list(
    ((await call('undertone/getMixes', const {}, true))['mixes']
        as Json?)?['mix'],
    ServerMix.fromJson,
  );

  Future<(ServerMix, List<Song>)> mix(String id) async {
    final m = (await call('undertone/getMix', {'id': id}, true))['mix'] as Json;
    return (ServerMix.fromJson(m), _list(m['song'], Song.fromJson));
  }

  Future<List<Album>> rediscover({int count = 10}) async => _list(
    ((await call('undertone/getRediscover', {
          'count': count,
        }, true))['albumList2']
        as Json?)?['album'],
    Album.fromJson,
  );

  Future<List<Album>> similarAlbums(String albumId, {int count = 10}) async =>
      _list(
        ((await call('undertone/getSimilarAlbums', {
              'id': albumId,
              'count': count,
            }, true))['albumList2']
            as Json?)?['album'],
        Album.fromJson,
      );

  /// [queueIds] oldest first; the engine continues from the last ones.
  Future<List<Song>> continuation(
    List<String> queueIds, {
    int count = 20,
  }) async => _list(
    ((await call('undertone/getContinuation', {
          'id': queueIds,
          'count': count,
        }))['songs']
        as Json?)?['song'],
    (j) => Song.fromJson(j, context: 'continuation'),
  );

  /// More of the same radio is asked with the songs it already gave in
  /// [exclude].
  Future<List<Song>> radio(
    RadioTuning tuning, {
    List<String> exclude = const [],
  }) async => _list(
    ((await call('undertone/getRadio', {
          'seed': tuning.seeds,
          'era': tuning.eras,
          'discovery': tuning.discovery,
          'exclude': exclude,
        }))['radio']
        as Json?)?['song'],
    (j) => Song.fromJson(j, context: 'radio'),
  );

  /// [context] is [Song.context].
  Future<void> reportPlay(
    String id, {
    required DateTime started,
    required int playedSeconds,
    String? context,
  }) => call('undertone/reportPlay', {
    'id': id,
    'time': started.millisecondsSinceEpoch,
    'played': playedSeconds,
    'context': context,
  });

  /// Changes only what is given; answers every preference after the change.
  Future<EnginePrefs> setPreferences({
    bool? enabled,
    bool? learnPlays,
    bool? learnSkips,
    bool? learnFavourites,
    int? discovery,
  }) async {
    final r = await call('undertone/setPreferences', {
      'enabled': enabled,
      'learnPlays': learnPlays,
      'learnSkips': learnSkips,
      'learnFavourites': learnFavourites,
      'discovery': discovery,
    });
    _forgetEngineAnswers();
    // Both answer the same payload. Without this the next run starts from
    // the kept preferences of before the change, offline for as long as the
    // server is out of reach.
    _replaceKept('undertone/getPreferences', const {}, r);
    return EnginePrefs.fromJson(r['preferences'] as Json? ?? const {});
  }
}
