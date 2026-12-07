import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'cache.dart';
import 'subsonic.dart';

/// Songs kept on the device together: an album, a playlist, the liked songs
/// or a single song. [data] is the server's own JSON, so a screen opens a
/// pack like the real thing when the server is out of reach.
// ponytail: a snapshot. A playlist that changes on the server is not
// followed; remove the download and take it again to refresh it.
class Pack {
  Pack(this.key, this.kind, this.title, this.data);

  Pack.album(Album a) : this('album:${a.id}', 'Album', a.name, a.json);

  Pack.playlist(Playlist p)
    : this('playlist:${p.id}', 'Playlist', p.name, p.json);

  Pack.list(String key, String title, List<Song> songs)
    : this(key, 'Playlist', title, {
        'entry': [for (final s in songs) s.json],
      });

  Pack.song(Song s)
    : this('song:${s.id}', 'Song', s.title, {
        'coverArt': ?s.coverArt,
        'entry': [s.json],
      });

  Pack.fromJson(Json j)
    : this(
        j['key'] as String,
        j['kind'] as String,
        j['title'] as String,
        j['data'] as Json,
      );

  /// `album:<id>`, `playlist:<id>`, `song:<id>` or `liked`.
  final String key;

  /// "Album", "Playlist" or "Song", as shown in the list of downloads.
  final String kind;
  final String title;
  final Json data;

  String? get coverArt => data['coverArt']?.toString();

  late final List<Song> songs = [
    for (final s in (data['song'] ?? data['entry']) as List? ?? const [])
      Song.fromJson(s as Json),
  ];

  Json toJson() => {'key': key, 'kind': kind, 'title': title, 'data': data};
}

String _md5(String s) => md5.convert(utf8.encode(s)).toString();

/// What the app keeps on the device for good: downloaded music and the
/// history of what was played. Nothing here exists in a browser.
mixin Offline on ChangeNotifier {
  Subsonic? get api;
  bool get onCell;
  String str(String key, String fallback);
  bool flag(String key, [bool fallback = false]);
  Uri streamUri(Song s, String quality);

  static const downloadLimits = {
    '16 GB': 16,
    '32 GB': 32,
    '64 GB': 64,
    'No limit': 0,
  };

  late final Directory _support;
  Directory get _dir => Directory('${_support.path}/downloads');

  /// What is downloaded from the server in use.
  List<Pack> packs = [];

  /// Keys of the packs whose songs are being fetched.
  final downloading = <String>{};

  /// Size of every downloaded file, by name.
  final _files = <String, int>{};
  final _cancelled = <String>{};
  var _fetching = false, _again = false;

  Future<void> initOffline() async {
    if (kIsWeb) return;
    _support = await getApplicationSupportDirectory();
    _pendingFile = File('${_support.path}/pending-plays.jsonl');
    await _dir.create(recursive: true);
    for (final f in _dir.listSync().whereType<File>()) {
      if (f.path.endsWith('.part')) {
        f.deleteSync();
      } else {
        _files[f.uri.pathSegments.last] = f.lengthSync();
      }
    }
    _loadHistory();
  }

  String _name(Song s) => _md5('${api!.id} ${s.id}');
  File get _index => File('${_support.path}/packs-${_md5(api!.id)}.json');

  /// Reads the packs of the server in use, and goes on with what they miss.
  void loadPacks() {
    packs = [];
    if (kIsWeb || api == null) return;
    try {
      packs = [
        for (final p in jsonDecode(_index.readAsStringSync()) as List)
          Pack.fromJson(p as Json),
      ];
    } on Object {
      // No index yet, or an unreadable one: nothing is downloaded.
    }
    _again = true;
    unawaited(_fetch(quiet: true));
  }

  void _save() =>
      _index.writeAsStringSync(jsonEncode([for (final p in packs) p.toJson()]));

  Pack? pack(String key) => packs.where((p) => p.key == key).firstOrNull;
  bool isDownloaded(String key) => pack(key) != null;

  /// The downloaded file of [s], or null when it is not on the device.
  File? offlineFile(Song s) {
    if (kIsWeb || api == null) return null;
    final name = _name(s);
    return _files.containsKey(name) ? File('${_dir.path}/$name') : null;
  }

  int get downloadedBytes => _files.values.fold(0, (a, b) => a + b);

  int packBytes(Pack p) =>
      p.songs.fold(0, (a, s) => a + (_files[_name(s)] ?? 0));

  void toggleDownload(Pack p) {
    if (kIsWeb) {
      toast('A browser can’t keep downloads; use the app');
    } else if (isDownloaded(p.key)) {
      removeDownload(p.key);
      toast('Download removed');
    } else {
      packs = [...packs, p];
      _save();
      toast('Downloading ${p.title}');
      notifyListeners();
      _again = true;
      unawaited(_fetch());
    }
  }

  void removeDownload(String key) {
    final gone = pack(key);
    if (gone == null) return;
    if (downloading.contains(key)) _cancelled.add(key);
    packs = [...packs.where((p) => p != gone)];
    _save();
    final kept = {
      for (final p in packs)
        for (final s in p.songs) _name(s),
    };
    for (final s in gone.songs) {
      final name = _name(s);
      if (!kept.contains(name) && _files.remove(name) != null) {
        File('${_dir.path}/$name').deleteSync();
      }
    }
    notifyListeners();
  }

  void removeAllDownloads() {
    for (final p in [...packs]) {
      removeDownload(p.key);
    }
  }

  /// Why nothing may be downloaded right now, or null.
  String? _blocked() {
    if (onCell && !flag('cellDl')) return 'Downloads wait for Wi-Fi';
    final gb = downloadLimits[str('dlLimit', '32 GB')] ?? 0;
    return gb > 0 && downloadedBytes >= gb * 1024 * 1024 * 1024
        ? 'Download limit reached'
        : null;
  }

  /// Fetches, one at a time, the songs the packs miss. [quiet] keeps a
  /// failure silent: the app start retries without being asked.
  // ponytail: a download that stops (network, limit, mobile data) waits for
  // the next app start or the next download; no retry timer.
  Future<void> _fetch({bool quiet = false}) async {
    if (_fetching) return;
    _fetching = true;
    try {
      do {
        _again = false;
        final server = api;
        if (server == null) return;
        for (final p in [...packs]) {
          for (final s in p.songs) {
            if (api != server || !packs.contains(p)) break;
            final name = _name(s);
            if (_files.containsKey(name)) continue;
            final stop = _blocked();
            if (stop != null) {
              if (!quiet) toast(stop);
              return;
            }
            if (downloading.add(p.key)) notifyListeners();
            final file = File('${_dir.path}/$name');
            final d = download(
              streamUri(s, str('quality.dl', 'Original')),
              file,
            );
            await d.done;
            if (d.error != null) {
              if (!quiet) toast('Download of ${p.title} stopped');
              return;
            }
            if (_cancelled.remove(p.key)) {
              file.deleteSync();
              break;
            }
            _files[name] = file.lengthSync();
          }
          if (downloading.remove(p.key)) notifyListeners();
        }
      } while (_again);
    } finally {
      _fetching = false;
      _cancelled.clear();
      downloading.clear();
      notifyListeners();
    }
  }

  /// Plays recorded on this device, on every server.
  int plays = 0;
  DateTime? playsSince;
  final _lastPlayed = <String, DateTime>{};

  File get _history => File('${_support.path}/history.jsonl');

  /// When the album, artist, playlist (pack key) or `station:<id>` [id] of
  /// the server in use was last played here.
  DateTime? playedAt(String? id) => _lastPlayed['${api?.base} $id'];

  // ponytail: the whole file is read at start to count it; keep a summary
  // beside it if years of plays ever make that slow.
  void _loadHistory() {
    if (!_history.existsSync()) return;
    for (final line in _history.readAsLinesSync()) {
      try {
        _count(jsonDecode(line) as Json);
      } on Object {
        // A line cut short by a crash.
      }
    }
  }

  void _count(Json j) {
    final at = DateTime.fromMillisecondsSinceEpoch(j['at'] as int);
    // A station line has no song: it dates the station without being a play.
    if (j['id'] != null) {
      plays++;
      playsSince ??= at;
    }
    for (final k in const ['albumId', 'artistId', 'source']) {
      if (j[k] != null) _lastPlayed['${j['base']} ${j[k]}'] = at;
    }
  }

  void recordPlay(Song s, {String? source}) => _record({
    'id': s.id,
    'title': s.title,
    'artist': s.artist,
    'album': s.album,
    'albumId': ?s.albumId,
    'artistId': ?s.artistId,
    'source': ?source,
  });

  void recordStation(Station s) =>
      _record({'title': s.name, 'source': 'station:${s.id}'});

  void _record(Json what) {
    if (kIsWeb || api == null) return;
    final j = {
      'at': DateTime.now().millisecondsSinceEpoch,
      'base': api!.base,
      ...what,
    };
    _history.writeAsStringSync('${jsonEncode(j)}\n', mode: FileMode.append);
    _count(j);
    notifyListeners();
  }

  /// Writes the history as one JSON array and returns the path of the file.
  Future<String> exportHistory() async {
    if (kIsWeb) throw UnsupportedError('A browser keeps no history');
    final dir = await getDownloadsDirectory() ?? _support;
    await dir.create(recursive: true);
    final lines = _history.existsSync()
        ? _history.readAsLinesSync().where((l) => l.isNotEmpty)
        : const <String>[];
    final out = File('${dir.path}/undertone-history.json');
    await out.writeAsString('[\n${lines.join(',\n')}\n]\n');
    return out.path;
  }

  void clearHistory() {
    if (kIsWeb) return;
    if (_history.existsSync()) _history.deleteSync();
    plays = 0;
    playsSince = null;
    _lastPlayed.clear();
    notifyListeners();
  }

  /// Where plays wait for the engine; null in a browser, where they wait in
  /// [_pendingInMemory].
  File? _pendingFile;
  final _pendingInMemory = <String>[];

  List<String> _pending() {
    final file = _pendingFile;
    if (file == null) return [..._pendingInMemory];
    return file.existsSync() ? file.readAsLinesSync() : const [];
  }

  void _setPending(List<String> lines) {
    final file = _pendingFile;
    if (file == null) {
      _pendingInMemory
        ..clear()
        ..addAll(lines);
    } else {
      file.writeAsStringSync(lines.map((l) => '$l\n').join());
    }
  }

  /// Keeps a play of song [id] on the server whose [Subsonic.id] is
  /// [server], until [flushPlays] sends it to the engine.
  void queuePlay(
    String server,
    String id,
    DateTime started,
    int playedSeconds,
  ) {
    final line = jsonEncode({
      'server': server,
      'id': id,
      'time': started.millisecondsSinceEpoch,
      'played': playedSeconds,
    });
    final file = _pendingFile;
    if (file == null) {
      _pendingInMemory.add(line);
    } else {
      file.writeAsStringSync('$line\n', mode: FileMode.append);
    }
  }

  var _sending = false;
  Subsonic? _sendAgain;

  /// Sends the kept plays of [api], oldest first. One that fails stays for
  /// the next time; one that cannot be read is dropped. A call made while
  /// plays are being sent is taken up once they are.
  Future<void> flushPlays(Subsonic api) async {
    if (_sending) {
      _sendAgain = api;
      return;
    }
    _sending = true;
    try {
      for (Subsonic? next = api; next != null; next = _sendAgain) {
        _sendAgain = null;
        await _sendPlays(next);
      }
    } finally {
      _sending = false;
    }
  }

  Future<void> _sendPlays(Subsonic api) async {
    final lines = _pending();
    if (lines.isEmpty) return;
    final kept = <String>[];
    var reachable = true;
    for (final line in lines) {
      final ({String server, String id, int time, int played}) play;
      try {
        final j = jsonDecode(line) as Json;
        play = (
          server: j['server'] as String,
          id: j['id'] as String,
          time: j['time'] as int,
          played: j['played'] as int,
        );
      } on Object {
        continue;
      }
      if (!reachable || play.server != api.id) {
        kept.add(line);
        continue;
      }
      try {
        await api.reportPlay(
          play.id,
          started: DateTime.fromMillisecondsSinceEpoch(play.time),
          playedSeconds: play.played,
        );
      } on Unreachable {
        reachable = false;
        kept.add(line);
      } on SubsonicError {
        kept.add(line);
      }
    }
    // Plays queued while these were sent were appended after them.
    _setPending([...kept, ..._pending().skip(lines.length)]);
  }
}
