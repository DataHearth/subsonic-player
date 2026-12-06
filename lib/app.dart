import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cache.dart';
import 'subsonic.dart';
import 'theme.dart';

final messengerKey = GlobalKey<ScaffoldMessengerState>();

/// The one app-wide state object: session, settings, playback queue.
/// Widgets rebuild on it with `ListenableBuilder(listenable: app, ...)`.
final app = AppState();

/// Selected bottom tab: 0 Home, 1 Search, 2 Library, 3 Radio.
final tab = ValueNotifier<int>(0);

/// The navigator inside each bottom tab.
final tabNavs = List.generate(4, (_) => GlobalKey<NavigatorState>());

void toast(String message, {String? action, VoidCallback? onAction}) {
  final m = messengerKey.currentState;
  final ctx = messengerKey.currentContext;
  if (m == null || ctx == null) return;
  final t = UT.of(ctx);
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: t.snackBg,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: Duration(milliseconds: action == null ? 2600 : 4000),
        content: Text(message, style: ts(14, 400, color: t.snackInk)),
        action: action == null
            ? null
            : SnackBarAction(
                label: action,
                textColor: t.snackAccent,
                onPressed: onAction ?? () {},
              ),
      ),
    );
}

/// Marks a control of the design canvas that has nothing behind it yet.
/// `rg "unwired\(|UNWIRED"` lists everything that is not wired: calls to this
/// function, `// UNWIRED:` comments, and the sample data in `unwired.dart`.
void unwired(String what) => toast('Not wired yet: $what');

class AppState extends ChangeNotifier {
  late final SharedPreferences prefs;
  static final _android =
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  final _eq = AndroidEqualizer();
  late final player = AudioPlayer(
    audioPipeline: _android ? AudioPipeline(androidAudioEffects: [_eq]) : null,
  );

  Subsonic? api;

  List<Song> queue = [];
  int index = 0;

  /// Label of what the queue was started from ("Next from …").
  String from = '';

  /// Set while an internet radio station plays instead of the queue.
  Station? live;
  List<Station> _liveSet = const [];

  /// Dominant colour of the current artwork, null until it is known.
  Color? artColor;

  String sleepLabel = 'Off';
  Timer? _sleep;
  String? _scrobbled;

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    await initCache();
    final saved = prefs.getString('server');
    if (saved != null) {
      try {
        api = Subsonic.fromJson(jsonDecode(saved) as Json);
      } on Object {
        await prefs.remove('server');
      }
    }
    player.currentIndexStream.listen((i) {
      if (i == null ||
          live != null ||
          i == index && _artFor == current?.coverArt) {
        return;
      }
      index = i;
      _trackChanged();
    });
    player.playingStream.listen((_) => notifyListeners());
    unawaited(applyEq());
    unawaited(trimCaches());
    player.positionStream.listen(_maybeScrobble);
    player.errorStream.listen((e) => toast('Playback error: ${e.message}'));
  }

  bool flag(String key, [bool fallback = false]) =>
      prefs.getBool('tg.$key') ?? fallback;

  void setFlag(String key, bool value) {
    prefs.setBool('tg.$key', value);
    notifyListeners();
  }

  String str(String key, String fallback) =>
      prefs.getString('s.$key') ?? fallback;

  void setStr(String key, String value) {
    prefs.setString('s.$key', value);
    notifyListeners();
  }

  /// Gain in dB of the five bands the equalizer sheet shows.
  List<int> get eqGains => [
    for (final g in str('eqGains', '0,0,0,0,0').split(',')) int.parse(g),
  ];

  // UNWIRED: Android only; the other platforms' backends have no equalizer.
  Future<void> applyEq() async {
    if (!_android) return;
    await _eq.setEnabled(flag('eqOn', true));
    // Completes on the first load: only the platform knows its bands.
    final device = await _eq.parameters;
    final gains = eqGains, n = device.bands.length;
    for (var i = 0; i < n; i++) {
      // The device chooses how many bands it has; spread ours across them.
      final ours = n < 2 ? 2 : (i * (gains.length - 1) / (n - 1)).round();
      await device.bands[i].setGain(
        gains[ours].toDouble().clamp(device.minDecibels, device.maxDecibels),
      );
    }
  }

  ThemeMode get themeMode => switch (str('theme', 'system')) {
    'light' => ThemeMode.light,
    'system' => ThemeMode.system,
    _ => ThemeMode.dark,
  };

  bool get dynamicColor => flag('dynamic', true);

  /// Player surface colours for the current track.
  Tint tint(UT t) => Tint.of(t, dynamicColor ? artColor : null);

  /// Returns null on success, or the message to show.
  Future<String?> connect(
    String url,
    String user,
    String secret, {
    bool legacy = false,
  }) async {
    var base = url.trim();
    if (base.isEmpty) return 'Enter your server address.';
    if (!base.contains('://')) base = 'https://$base';
    final candidate = Subsonic.login(base, user, secret, legacy: legacy);
    try {
      await candidate.ping();
    } on SubsonicError catch (e) {
      return e.message;
    }
    api = candidate;
    // ponytail: credentials (salted token, or the password in legacy mode) sit
    // in shared_preferences; move to flutter_secure_storage (needs libsecret
    // in the flake for Linux) before shipping.
    await prefs.setString('server', jsonEncode(candidate.toJson()));
    notifyListeners();
    return null;
  }

  Future<void> signOut() async {
    await player.stop();
    queue = [];
    live = null;
    api = null;
    await prefs.remove('server');
    notifyListeners();
  }

  Song? get current => index >= 0 && index < queue.length ? queue[index] : null;
  bool get hasMedia => live != null || current != null;
  bool get playing => player.playing;

  /// Songs after the current one, in the order they will play.
  List<Song> get upNext {
    if (live != null || queue.isEmpty) return const [];
    final order = player.shuffleModeEnabled ? player.effectiveIndices : null;
    if (order == null || order.length != queue.length) {
      return queue.sublist((index + 1).clamp(0, queue.length));
    }
    final at = order.indexOf(index);
    return [for (final i in order.sublist(at + 1)) queue[i]];
  }

  AudioSource _source(Song s) {
    // UNWIRED: one quality for every network. Telling Wi-Fi from mobile data
    // needs a connectivity plugin; `quality.cell` is stored but never read.
    final q = str('quality.wifi', 'Original').split(' ');
    final original = q.length < 2;
    final uri = Uri.parse(
      api!.streamUrl(
        s.id,
        format: original ? null : q[0].toLowerCase(),
        maxBitRate: original ? null : int.tryParse(q[1]),
      ),
    );
    if (kIsWeb) return AudioSource.uri(uri);
    return _CachedSource(uri, _audioFile(s), s.contentType ?? 'audio/mpeg');
  }

  File _audioFile(Song s) => cacheFile(
    'audio',
    '${api!.base} ${s.id} ${str('quality.wifi', 'Original')}',
  );

  static const _mb = 1024 * 1024;
  static const cacheLimits = {
    '500 MB': 500 * _mb,
    '2 GB': 2048 * _mb,
    '8 GB': 8192 * _mb,
    '32 GB': 32768 * _mb,
  };
  String get cacheLimit => str('cacheLimit', '2 GB');

  /// Brings the audio cache under its limit, or empties both caches with
  /// [purge]; the track being played stays. Returns the bytes freed.
  Future<int> trimCaches({bool purge = false}) async {
    if (kIsWeb) return 0;
    final song = current;
    return await trimCache(
          cacheDir('audio'),
          purge ? 0 : cacheLimits[cacheLimit] ?? cacheLimits['2 GB']!,
          keep: song == null || api == null ? null : _audioFile(song).path,
        ) +
        await trimCache(cacheDir('covers'), purge ? 0 : coverCacheBytes);
  }

  /// Downloads the track being played, then the next two of the play order,
  /// so a track change does not wait for the network.
  Future<void> _prefetch() async {
    final playing = current;
    if (kIsWeb || playing == null || live != null || api == null) return;
    final sources = [
      for (final s in [playing, ...upNext.take(2)]) _source(s) as _CachedSource,
    ];
    keepDownloads({for (final s in sources) s.file.path});
    for (final s in sources) {
      // A track change started its own round.
      if (current != playing) return;
      if (s.file.existsSync()) continue;
      final d = download(s.url, s.file);
      // One at a time, so the track being heard gets the whole connection.
      await d.done;
      if (d.error != null) return;
    }
  }

  /// Cover art [art] at [size] pixels, from the disk cache when it is there.
  ImageProvider cover(String art, int size) =>
      coverImage(api!.coverUrl(art, size), '${api!.base} $art $size');

  Future<void> play(List<Song> songs, {int index = 0, String from = ''}) async {
    if (songs.isEmpty || api == null) return;
    live = null;
    queue = [...songs];
    this.index = index.clamp(0, songs.length - 1);
    this.from = from;
    _trackChanged();
    // Before the load, so the controls answer the tap and not the network.
    unawaited(player.play());
    try {
      await player.setAudioSources(
        [for (final s in queue) _source(s)],
        initialIndex: this.index,
        initialPosition: Duration.zero,
      );
      unawaited(_prefetch());
    } on Exception catch (e) {
      unawaited(player.pause());
      toast('Can’t play this: $e');
    }
  }

  Future<void> playStation(Station station, [List<Station>? among]) async {
    live = station;
    _liveSet = among ?? [station];
    artColor = null;
    notifyListeners();
    unawaited(player.play());
    try {
      await player.setAudioSources([
        AudioSource.uri(Uri.parse(station.streamUrl)),
      ]);
    } on Exception catch (e) {
      unawaited(player.pause());
      toast('Can’t play ${station.name}: $e');
    }
  }

  void toggle() => player.playing ? player.pause() : player.play();

  void next() => _step(1);
  void prev() => _step(-1);

  void _step(int dir) {
    if (live != null) {
      if (_liveSet.length < 2) return;
      final i = (_liveSet.indexOf(live!) + dir) % _liveSet.length;
      playStation(_liveSet[i], _liveSet);
    } else if (dir > 0) {
      player.seekToNext();
    } else if (player.position > const Duration(seconds: 3) ||
        !player.hasPrevious) {
      player.seek(Duration.zero);
    } else {
      player.seekToPrevious();
    }
  }

  void jumpTo(int i) {
    if (i < 0 || i >= queue.length) return;
    player.seek(Duration.zero, index: i);
    player.play();
  }

  void playNext(Song s) => insertAt(index + 1, s);
  void addToQueue(Song s) => insertAt(queue.length, s);

  void insertAt(int i, Song s) {
    if (queue.isEmpty || live != null) {
      play([s]);
      return;
    }
    i = i.clamp(0, queue.length);
    queue.insert(i, s);
    if (i <= index) index++;
    player.insertAudioSource(i, _source(s));
    notifyListeners();
  }

  /// Returns the removed song so the caller can offer an undo.
  Song? removeAt(int i) {
    if (i < 0 || i >= queue.length || i == index) return null;
    final s = queue.removeAt(i);
    if (i < index) index--;
    player.removeAudioSourceAt(i);
    notifyListeners();
    return s;
  }

  bool get shuffle => player.shuffleModeEnabled;
  LoopMode get repeat => player.loopMode;

  Future<void> toggleShuffle() async {
    if (!shuffle) await player.shuffle();
    await player.setShuffleModeEnabled(!shuffle);
    notifyListeners();
  }

  Future<void> cycleRepeat() async {
    await player.setLoopMode(switch (repeat) {
      LoopMode.off => LoopMode.all,
      LoopMode.all => LoopMode.one,
      LoopMode.one => LoopMode.off,
    });
    notifyListeners();
  }

  /// [after] null turns the timer off.
  void setSleep(String label, Duration? after) {
    _sleep?.cancel();
    sleepLabel = after == null ? 'Off' : label;
    if (after != null) {
      _sleep = Timer(after, () {
        player.pause();
        sleepLabel = 'Off';
        notifyListeners();
      });
    }
    notifyListeners();
  }

  Future<void> toggleStar(Song s) async {
    s.starred = !s.starred;
    notifyListeners();
    try {
      await api!.star(id: s.id, on: s.starred);
    } on SubsonicError catch (e) {
      s.starred = !s.starred;
      notifyListeners();
      toast(e.message);
    }
  }

  Future<void> toggleStarAlbum(Album a) async {
    a.starred = !a.starred;
    notifyListeners();
    try {
      await api!.star(albumId: a.id, on: a.starred);
    } on SubsonicError catch (e) {
      a.starred = !a.starred;
      notifyListeners();
      toast(e.message);
    }
  }

  String? _artFor;

  void _trackChanged() {
    notifyListeners();
    final song = current;
    if (song == null) return;
    unawaited(_prefetch());
    if (flag('scrobble')) {
      api?.scrobble(song.id, submission: false).ignore();
    }
    final art = song.coverArt;
    if (art == _artFor) return;
    _artFor = art;
    if (art == null) {
      artColor = null;
      notifyListeners();
      return;
    }
    ColorScheme.fromImageProvider(provider: cover(art, 96))
        .then((scheme) {
          if (_artFor != art) return;
          artColor = scheme.primary;
          notifyListeners();
        })
        .catchError((Object _) {
          // The web build cannot read pixels of an image served without CORS
          // headers; the player then keeps the plain theme colours.
          if (_artFor == art) artColor = null;
        });
  }

  void _maybeScrobble(Duration position) {
    final song = current;
    if (song == null || live != null || !flag('scrobble')) return;
    if (_scrobbled == song.id || song.duration == 0) return;
    if (position.inSeconds * 2 >= song.duration) {
      _scrobbled = song.id;
      api?.scrobble(song.id).ignore();
    }
  }
}

String clock(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

String clockS(int seconds) => clock(Duration(seconds: seconds));

/// "9 tracks · 50 min", the canvas' album and playlist meta line.
String tracksMeta(int count, int seconds) {
  final m = (seconds / 60).round();
  final d = m >= 60 ? '${m ~/ 60} h ${m % 60} min' : '$m min';
  return '$count ${count == 1 ? 'track' : 'tracks'} · $d';
}

/// Plays [file] once it is cached, and until then the download that fills it.
// ignore: experimental_member_use
class _CachedSource extends StreamAudioSource {
  _CachedSource(this.url, this.file, this.type);
  final Uri url;
  final File file;
  final String type;

  @override
  // ignore: experimental_member_use
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final from = start ?? 0;
    if (file.existsSync()) {
      final length = file.lengthSync();
      // ignore: experimental_member_use
      return StreamAudioResponse(
        sourceLength: length,
        contentLength: (end ?? length) - from,
        offset: from,
        stream: file.openRead(from, end),
        contentType: type,
      );
    }
    final d = download(url, file);
    await d.ready;
    if (d.error != null) throw d.error!;
    final last = end ?? d.total;
    // ignore: experimental_member_use
    return StreamAudioResponse(
      sourceLength: d.total,
      contentLength: last == null ? null : last - from,
      offset: from,
      // A seek far past what has arrived is answered by the server, so it
      // does not wait for everything in between.
      stream: from > d.received + rangePiece
          ? fetchRanged(url, start: from, end: end)
          : d.read(from, end),
      contentType: type,
    );
  }
}
