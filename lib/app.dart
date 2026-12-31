import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cache.dart';
import 'offline.dart';
import 'stream_check.dart';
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
///
/// Sample data and these calls are reachable only behind [AppState.has]: a
/// marker sits in a declaration that asks `app.has(...)`, or names the gate
/// that guards every way to it. `test/gate_test.dart` holds the line.
void unwired(String what) => toast('Not wired yet: $what');

/// Lets the hosts the user chose to trust present any certificate. Covers the
/// API, the covers and the songs; a radio station is played by the platform
/// and never passes through here, and a browser decides on its own.
class _Trust extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..badCertificateCallback = (_, host, _) => app.trusts(host);
}

class AppState extends ChangeNotifier with Offline {
  late final SharedPreferences prefs;

  /// just_audio only has an equalizer on Android.
  static final hasEq =
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  final _eq = AndroidEqualizer();
  late final player = AudioPlayer(
    audioPipeline: hasEq ? AudioPipeline(androidAudioEffects: [_eq]) : null,
  );

  @override
  Subsonic? api;

  /// Every saved server; [api] is the one in use.
  List<Subsonic> servers = [];

  /// The Undertone engine in front of [api], null when there is none.
  Engine? engine;

  /// Whether the server can search and add music outside its library,
  /// engine or none.
  bool addsMusic = false;

  /// Whether the engine provides [feature] and the user has recommendations
  /// on. Every engine-backed surface is built only when this holds.
  bool has(String feature) {
    final e = engine;
    return e != null && e.prefs.enabled && e.features.contains(feature);
  }

  /// Asks [api] for its engine. A server that cannot be reached keeps the
  /// engine shown, so the app opens offline as it was left.
  Future<void> loadEngine() async {
    final server = api;
    Engine? found;
    try {
      found = await server?.engine();
    } on Unreachable {
      if (api == server) {
        addsMusic = server?.addsMusic ?? false;
        notifyListeners();
      }
      return;
    } on SubsonicError {
      found = null;
    }
    if (api != server) return;
    engine = found;
    addsMusic = server?.addsMusic ?? false;
    notifyListeners();
    _flushPending();
  }

  /// Sets the engine's discovery level, 0 to 4.
  Future<void> setDiscovery(int level) =>
      _setPrefs((server) => server.setPreferences(discovery: level));

  /// Changes the given recommendation preferences on the engine.
  Future<void> setEnginePref({
    bool? enabled,
    bool? learnPlays,
    bool? learnSkips,
    bool? learnFavourites,
  }) => _setPrefs(
    (server) => server.setPreferences(
      enabled: enabled,
      learnPlays: learnPlays,
      learnSkips: learnSkips,
      learnFavourites: learnFavourites,
    ),
  );

  Future<void> _setPrefs(Future<EnginePrefs> Function(Subsonic) change) async {
    final server = api;
    if (server == null || engine == null) return;
    final EnginePrefs prefs;
    try {
      prefs = await change(server);
    } on SubsonicError catch (err) {
      toast(err.message);
      return;
    }
    if (api != server || engine == null) return;
    engine = Engine(engine!.features, prefs);
    notifyListeners();
    _flushPending();
  }

  /// Plays are reported only while the user has recommendations and
  /// learning from plays on; until then they wait on the device.
  bool get _learns {
    final p = engine?.prefs;
    return p != null && p.enabled && p.learnPlays;
  }

  void _flushPending() {
    final server = api;
    if (server != null && _learns) unawaited(flushPlays(server));
  }

  /// On mobile data and nothing better.
  @override
  bool onCell = false;

  List<Song> queue = [];
  int index = 0;

  /// Label of what the queue was started from ("Next from …").
  String from = '';

  /// Set while an internet radio station plays instead of the queue.
  Station? live;
  List<Station> _liveSet = const [];

  /// What the station in [live] says it is playing, null when it says
  /// nothing. Only Android's player reads it, and not from HLS streams.
  OnAir? get onAir {
    final said = live == null || _icy == _staleIcy ? null : _icy;
    final now = OnAir.parse(said);
    return now?.title == live?.name ? null : now;
  }

  String? _icy;

  /// The player goes on repeating the last title of the station before until
  /// the new one gives its first, which many never do.
  String? _staleIcy;
  String? _stationUrl;

  /// The station whose failure to load [_loadStation] tells itself.
  Station? _loadingStation;

  @visibleForTesting
  void icyChanged(String? title) {
    if (title == _icy) return;
    _icy = title;
    if (title != _staleIcy) _staleIcy = null;
    if (live != null) notifyListeners();
  }

  /// Dominant colour of the current artwork, null until it is known.
  Color? artColor;

  String sleepLabel = 'Off';
  Timer? _sleep;
  String? _scrobbled, _playedFrom;

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    await initCache();
    await initOffline();
    if (!kIsWeb) HttpOverrides.global = _Trust();
    try {
      // 'server' is where the single server of earlier versions was kept.
      final one = prefs.getString('server');
      servers = [
        for (final j in jsonDecode(
          prefs.getString('servers') ?? (one == null ? '[]' : '[$one]'),
        ) as List)
          Subsonic.fromJson(j as Json),
      ];
    } on Object {
      servers = [];
    }
    if (servers.isNotEmpty) {
      api =
          servers[(prefs.getInt('activeServer') ?? 0).clamp(
            0,
            servers.length - 1,
          )];
      _keepAnswers();
      unawaited(loadEngine());
    }
    try {
      final net = Connectivity();
      networkChanged(await net.checkConnectivity());
      net.onConnectivityChanged.listen(networkChanged, onError: (Object _) {});
    } on Object {
      // No way to tell on this platform: treated as Wi-Fi.
    }
    loadPacks();
    if (flag('scanOnOpen')) api?.startScan().ignore();
    player.currentIndexStream.listen(indexChanged);
    player.playingStream.listen((playing) {
      if (!playing) _keepHeard();
      notifyListeners();
    });
    unawaited(applyEq());
    unawaited(trimCaches());
    player.positionStream.listen(positionChanged);
    player.processingStateStream.listen((s) {
      if (s == ProcessingState.completed) _heardEnds(next: _heard);
    });
    player.icyMetadataStream.listen((m) => icyChanged(m?.info?.title));
    player.errorStream.listen((e) {
      if (live == null || !identical(live, _loadingStation)) {
        toast('Playback error: ${e.message}');
      }
    });
  }

  @override
  bool flag(String key, [bool fallback = false]) =>
      prefs.getBool('tg.$key') ?? fallback;

  void setFlag(String key, bool value) {
    prefs.setBool('tg.$key', value);
    if (key == 'normalize') _applyGain();
    notifyListeners();
  }

  var _online = true;

  @visibleForTesting
  void networkChanged(List<ConnectivityResult> now) {
    onCell =
        now.contains(ConnectivityResult.mobile) &&
        !now.contains(ConnectivityResult.wifi) &&
        !now.contains(ConnectivityResult.ethernet);
    final online = now.any((c) => c != ConnectivityResult.none);
    // The engine may have been out of reach when it was asked; loadEngine
    // sends the plays that wait.
    if (online && !_online) unawaited(loadEngine());
    _online = online;
  }

  bool trusts(String host) =>
      (prefs.getStringList('trustedHosts') ?? const []).contains(host);

  void setTrust(String host, bool on) {
    if (kIsWeb && on) toast('A browser decides this on its own');
    final hosts = {...?prefs.getStringList('trustedHosts')};
    on ? hosts.add(host) : hosts.remove(host);
    prefs.setStringList('trustedHosts', [...hosts]);
    notifyListeners();
  }

  @override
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

  Future<void> applyEq() async {
    if (!hasEq) return;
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
    bool selfSigned = false,
  }) async {
    var base = url.trim();
    if (base.isEmpty) return 'Enter your server address.';
    if (!base.contains('://')) base = 'https://$base';
    final host = Uri.tryParse(base)?.host ?? '';
    final trusted = trusts(host);
    if (selfSigned && !trusted) setTrust(host, true);
    final candidate = Subsonic.login(base, user, secret, legacy: legacy);
    try {
      await candidate.ping();
    } on SubsonicError catch (e) {
      if (!trusted) setTrust(host, false);
      return e.message;
    }
    final server = await candidate.identified();
    servers = [...servers.where((s) => s.id != server.id), server];
    await _use(server);
    return null;
  }

  Future<void> switchServer(Subsonic server) => _use(server);

  /// Moves when the server has newer lists than the ones kept from the last
  /// run, which the screens showed while waiting; see [Subsonic.call]. The
  /// engine is asked again too: one that came or went shows at once.
  late final fresh = ValueNotifier(0)
    ..addListener(() => unawaited(loadEngine()));

  void _keepAnswers() {
    if (kIsWeb) return;
    api
      ?..keep = (cacheDir('answers')..createSync(recursive: true))
      ..onFresh = () => fresh.value++;
  }

  /// Forgets the server in use and what was downloaded from it, then moves
  /// to another saved server, or to the sign-in screen when none is left.
  Future<void> signOut() async {
    _heard = null;
    dropPlaying();
    final gone = api;
    if (gone != null) forgetPlays(gone.id);
    removeAllDownloads();
    final kept = api?.keep;
    if (kept != null) {
      for (final f in kept.listSync().whereType<File>()) {
        if (f.uri.pathSegments.last.startsWith(api!.keptPrefix)) f.deleteSync();
      }
    }
    servers = [...servers.where((s) => s != api)];
    await _use(servers.firstOrNull);
  }

  /// Makes [server] the one in use. Every tab starts over: what they show
  /// belongs to the previous server.
  Future<void> _use(Subsonic? server) async {
    _heardEnds();
    await player.stop();
    queue = [];
    live = null;
    api = server;
    engine = null;
    addsMusic = false;
    _keepAnswers();
    unawaited(loadEngine());
    for (var i = 0; i < tabNavs.length; i++) {
      tabNavs[i] = GlobalKey<NavigatorState>();
    }
    tab.value = 0;
    // ponytail: credentials (salted token, or the password in legacy mode) sit
    // in shared_preferences; move to flutter_secure_storage (needs libsecret
    // in the flake for Linux) before shipping.
    await prefs.setString(
      'servers',
      jsonEncode([for (final s in servers) s.toJson()]),
    );
    await prefs.setInt(
      'activeServer',
      server == null ? 0 : max(0, servers.indexOf(server)),
    );
    await prefs.remove('server');
    loadPacks();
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

  /// The streaming quality for the network the device is on, as the
  /// settings label it: "Original", "Opus 192"…
  String get _quality => onCell
      ? str('quality.cell', 'Opus 192')
      : str('quality.wifi', 'Original');

  @override
  Uri streamUri(Song s, String quality) {
    final q = quality.split(' ');
    final original = q.length < 2;
    return Uri.parse(
      api!.streamUrl(
        s.id,
        format: original ? null : q[0].toLowerCase(),
        maxBitRate: original ? null : int.tryParse(q[1]),
      ),
    );
  }

  AudioSource _source(Song s) {
    final uri = streamUri(s, _quality);
    // What the system's media controls show for the track.
    final tag = MediaItem(
      id: s.id,
      title: s.title,
      artist: s.artist,
      album: s.album,
      duration: Duration(seconds: s.duration),
      artUri: s.coverArt == null
          ? null
          : Uri.parse(api!.coverUrl(s.coverArt!, 512)),
    );
    if (kIsWeb) return AudioSource.uri(uri, tag: tag);
    return _CachedSource(
      uri,
      _audioFile(s),
      s.contentType ?? 'audio/mpeg',
      tag,
    );
  }

  /// Where [s] plays from: its download, or else the cache.
  File _audioFile(Song s) =>
      offlineFile(s) ?? cacheFile('audio', '${api!.base} ${s.id} $_quality');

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

  /// [source] is the playlist the songs come from (a pack key), so the
  /// library can tell when it was last played. [radio] is what the engine's
  /// radio that gave the songs was asked.
  Future<void> play(
    List<Song> songs, {
    int index = 0,
    String from = '',
    String? source,
    RadioTuning? radio,
  }) async {
    if (songs.isEmpty || api == null) return;
    _playedFrom = source;
    _radio = radio;
    // A radio is already in the order the engine chose.
    if (radio != null) unawaited(player.setShuffleModeEnabled(false));
    live = null;
    _continuedAfter = null;
    queue = [...songs];
    this.index = index.clamp(0, songs.length - 1);
    this.from = from;
    _trackChanged();
    // Before the load, so the controls answer the tap and not the network.
    unawaited(player.play());
    final loaded = queue;
    _loading++;
    try {
      await player.setAudioSources(
        [for (final s in queue) _source(s)],
        initialIndex: this.index,
        initialPosition: Duration.zero,
        shuffleOrder: QueueOrder(),
      );
      _applyGain();
      unawaited(_prefetch());
    } on Exception catch (e) {
      // Something else started meanwhile and interrupted this load: pausing
      // here would stop what replaced it.
      if (identical(queue, loaded) && live == null) {
        unawaited(player.pause());
        toast('Can’t play this: $e');
      }
    } finally {
      _loading--;
    }
    if (_loading == 0) indexChanged(player.currentIndex);
  }

  /// How many queues are loading. Meanwhile the player reports where it was
  /// in the previous queue, clamped to the new one: on its last track when
  /// the new queue is shorter, at the position it had reached.
  var _loading = 0;

  Future<void> playAlbum(String id) async {
    try {
      final album = await _albumSongs(id);
      await play(album.songs, from: album.name);
    } on SubsonicError catch (e) {
      toast('Can’t play this: $e');
    }
  }

  /// The album with its songs, from the device when it is downloaded.
  Future<Album> _albumSongs(String id) async =>
      Album.fromJson(pack('album:$id')?.data ?? (await api!.album(id)).json);

  /// The queue [playArtist] is still adding albums to, or [shuffleArtist]
  /// still loading.
  List<Song>? _filling;

  /// Plays the artist's albums one after the other, as the server lists
  /// them. The first starts as soon as its songs are known; the others join
  /// the queue behind it, in that order, as theirs arrive.
  Future<void> playArtist(Artist artist) async {
    final albums = [for (final a in artist.albums) _albumSongs(a.id)..ignore()];
    List<Song>? q;
    try {
      for (final album in albums) {
        final songs = (await album).songs;
        if (songs.isEmpty) continue;
        if (q == null) {
          unawaited(play(songs, from: artist.name));
          q = _filling = queue;
          continue;
        }
        // The user played something else meanwhile.
        if (!identical(queue, q) || live != null) return;
        q.addAll(songs);
        notifyListeners();
        // Not awaited: it ends only after the first album has loaded, and
        // the player applies its playlist changes in the order they are made.
        unawaited(player.addAudioSources([for (final s in songs) _source(s)]));
      }
    } on SubsonicError catch (e) {
      toast(
        q == null
            ? 'Can’t play this: $e'
            : 'Can’t add the rest of ${artist.name}: $e',
      );
    } finally {
      if (q != null) _filled(q);
    }
  }

  /// Plays all the artist's songs in a random order, from a random one. It
  /// waits for every album: the player shuffles what it loads, and plays what
  /// is added later in order, after the rest.
  Future<void> shuffleArtist(Artist artist) async {
    final before = queue;
    final station = live;
    final songs = <Song>[];
    SubsonicError? error;
    for (final album in [
      for (final a in artist.albums) _albumSongs(a.id)..ignore(),
    ]) {
      try {
        songs.addAll((await album).songs);
      } on SubsonicError catch (e) {
        error = e;
      }
    }
    // The user played something else meanwhile.
    if (!identical(queue, before) || !identical(live, station)) return;
    if (error != null) {
      toast(
        songs.isEmpty
            ? 'Can’t play this: $error'
            : 'Can’t add the rest of ${artist.name}: $error',
      );
    }
    if (songs.isEmpty) return;
    unawaited(player.setShuffleModeEnabled(true));
    final started = play(
      songs,
      index: Random().nextInt(songs.length),
      from: artist.name,
    );
    // The play order is known once the queue has loaded; until then its last
    // song would pass for the end.
    final q = _filling = queue;
    await started;
    _filled(q);
  }

  /// [q] has all its songs.
  void _filled(List<Song> q) {
    if (!identical(_filling, q)) return;
    _filling = null;
    // Held back while songs were still to come: the queue's real end may be
    // the track playing now.
    if (identical(queue, q)) {
      _continuedAfter = null;
      unawaited(_continue());
    }
  }

  Future<void> playStation(Station station, [List<Station>? among]) async {
    _heardEnds();
    live = station;
    recordStation(station);
    _liveSet = among ?? [station];
    artColor = null;
    // So the track that follows the station gets its colour again.
    _artFor = null;
    _applyGain();
    notifyListeners();
    unawaited(player.play());
    await _loadStation(station);
  }

  /// A link that fails is looked at: one to a playlist file, as other apps
  /// save them, plays the stream it names; for the others, it tells why.
  Future<void> _loadStation(Station station) async {
    final link = station.streamUrl;
    if (link != _stationUrl) _staleIcy = _icy;
    _stationUrl = link;
    // What went wrong, if anything did.
    Future<Object?> load(String url) async {
      try {
        await player.setAudioSources([
          AudioSource.uri(
            Uri.parse(url),
            tag: MediaItem(id: station.id, title: station.name),
          ),
        ]);
      } on PlayerInterruptedException {
        // Something else was played meanwhile, or the same station again.
      } on Exception catch (e) {
        return e;
      }
      return null;
    }

    _loadingStation = station;
    var error = await load(link);
    if (error != null && identical(live, station)) {
      final found = await checkStream(link);
      if (found.problem != null) {
        error = found.problem;
      } else if (found.url != link && identical(live, station)) {
        error = await load(found.url);
      }
    }
    if (identical(_loadingStation, station)) _loadingStation = null;
    if (error != null && identical(live, station)) {
      unawaited(player.pause());
      toast('Can’t play ${station.name}: $error');
    }
  }

  /// Follows a change of [station] on the server. If it is the one in the
  /// player, a new stream URL is loaded, playing or paused as it was.
  // ponytail: a new name alone reaches the system's media controls the next
  // time the station is played; reloading for it would cut the sound.
  void stationChanged(Station station) {
    _liveSet = [for (final s in _liveSet) s.id == station.id ? station : s];
    final before = live;
    if (before?.id != station.id) return;
    live = station;
    notifyListeners();
    if (before!.streamUrl != station.streamUrl) {
      unawaited(_loadStation(station));
    }
  }

  /// Next and previous no longer reach the station [id]; if it is playing, it
  /// goes on.
  void stationDeleted(String id) => _liveSet = [
    for (final s in _liveSet)
      if (s.id != id || identical(s, live)) s,
  ];

  /// What the engine's radio is asked for [seeds] (song, album or artist
  /// ids); null without that engine, and without a seed, which its radio
  /// cannot do without. Without a [discovery] level it follows the user's
  /// preference.
  RadioTuning? radioTuning(
    List<String> seeds, {
    List<int> eras = const [],
    int? discovery,
  }) => has('radio') && seeds.isNotEmpty
      ? (
          seeds: seeds,
          eras: eras,
          discovery: discovery ?? engine!.prefs.discovery,
        )
      : null;

  /// Plays music close to [id] (a song, album or artist id), [first] leading.
  Future<void> startRadio(
    String id,
    String title, {
    Song? first,
    String? genre,
  }) async {
    final tuning = radioTuning([id]);
    var songs = <Song>[];
    if (tuning != null) {
      songs = await api!.radio(tuning);
    } else {
      // Similar songs come from a last.fm-style agent that many servers lack;
      // without one they answer with nothing, or with an error.
      try {
        songs = await api!.similarSongs(id);
      } on SubsonicError {
        // The genre below stands in.
      }
      if (songs.isEmpty && genre != null && genre.isNotEmpty) {
        songs = await api!.randomSongs(genre: genre);
      }
    }
    songs = [?first, ...songs.where((s) => s.id != first?.id)];
    if (songs.length <= (first == null ? 0 : 1)) {
      toast('Nothing close to $title on this server');
    } else {
      await play(songs, from: '$title radio', radio: tuning);
    }
  }

  // ponytail: turns loud tracks down, never quiet ones up: the player's
  // volume stops at 1. A real pre-amp needs an audio effect per platform
  // (AndroidLoudnessEnhancer on Android).
  void _applyGain() {
    final gain = flag('normalize', true) && live == null ? current?.gain : null;
    player.setVolume(
      gain == null ? 1 : pow(10, gain / 20).clamp(0.0, 1.0).toDouble(),
    );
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

  /// The player moved to track [i] of the queue.
  @visibleForTesting
  void indexChanged(int? i) {
    if (i == null || live != null || _loading > 0) return;
    if (i == index && _artFor == current?.coverArt) {
      // The volume follows the track even when nothing else changed: an
      // index left over from the previous queue can have reset it.
      _applyGain();
      return;
    }
    index = i;
    _trackChanged();
  }

  String? _artFor;

  /// The last track of the queue when the engine was asked to continue it.
  Song? _continuedAfter;

  /// What the engine's radio the queue was started from was asked, null for
  /// any other queue.
  RadioTuning? _radio;

  /// Appends the engine's continuation when the last track of the queue
  /// starts, at most once per queue end: more of the radio the queue was
  /// started from, so that it stays on its seeds. A failure or an empty
  /// answer leaves the queue as it is.
  Future<void> _continue() async {
    final server = api;
    final last = queue.lastOrNull;
    final radio = _radio;
    if (server == null || live != null) return;
    if (!has(radio == null ? 'continuation' : 'radio')) return;
    // A queue that repeats never ends; shuffled, it ends on the last track
    // of the play order, which upNext follows.
    if (last == null || upNext.isNotEmpty || repeat != LoopMode.off) return;
    if (identical(last, _continuedAfter) || identical(queue, _filling)) return;
    _continuedAfter = last;
    final q = queue;
    final List<Song> more;
    try {
      more = radio == null
          ? await server.continuation([
              for (final s in q.skip(max(0, q.length - 50))) s.id,
            ])
          : await server.radio(
              radio,
              exclude: [for (final s in q.skip(max(0, q.length - 100))) s.id],
            );
    } on Object {
      // A malformed answer throws a TypeError, not a SubsonicError.
      return;
    }
    // The user played something else, or added to the end, meanwhile.
    if (more.isEmpty || api != server || live != null) return;
    if (!identical(queue, q) || !identical(q.lastOrNull, last)) return;
    // Asked from inside the play that started an artist, before the queue
    // was known to be still filling.
    if (identical(q, _filling)) return;
    // The player reports the last index for an instant when a queue replaces
    // a longer one that was further along; the real end asks again.
    if (upNext.isNotEmpty) {
      _continuedAfter = null;
      return;
    }
    q.addAll(more);
    notifyListeners();
    await player.addAudioSources([for (final s in more) _source(s)]);
    unawaited(_prefetch());
  }

  /// The track being heard, since when, and how far it got: what the engine
  /// is told once it ends.
  Song? _heard;
  DateTime _heardSince = DateTime.now();
  Duration _heardTo = Duration.zero;

  /// How far [_heard] had got when it was last kept on disk.
  var _heardKept = 0;

  /// Reports [_heard] to the engine, then starts hearing [next].
  void _heardEnds({Song? next}) {
    final song = _heard, server = api;
    // ponytail: the seconds reported are the last position reached, not the
    // time actually listened, so a seek forward counts as listening. Track
    // real listening time if skips prove unreliable.
    final seconds = _heardTo.inSeconds;
    if (song != null && server != null && _learns && seconds >= 1) {
      queuePlay(server.id, song.id, _heardSince, seconds, song.context);
      unawaited(flushPlays(server));
    }
    dropPlaying();
    _heard = next;
    _heardSince = DateTime.now();
    _heardTo = Duration.zero;
    _heardKept = 0;
  }

  /// Keeps [_heard] on disk as it would be reported now, for a run that is
  /// killed before it ends.
  void _keepHeard() {
    final song = _heard, server = api;
    final seconds = _heardTo.inSeconds;
    if (song == null || server == null || !_learns || seconds < 1) return;
    _heardKept = seconds;
    keepPlaying(server.id, song.id, _heardSince, seconds, song.context);
  }

  /// The player reached [position] in the current track.
  @visibleForTesting
  void positionChanged(Duration position) {
    if (live != null || _loading > 0) return;
    // The furthest point, so a position of the next track that arrives
    // before its index does not erase the one that ended.
    if (position > _heardTo) _heardTo = position;
    if (_heardKept == 0 || _heardTo.inSeconds - _heardKept >= 5) _keepHeard();
    _maybeScrobble(position);
  }

  void _trackChanged() {
    notifyListeners();
    _applyGain();
    final song = current;
    _heardEnds(next: song);
    if (song == null) return;
    unawaited(_prefetch());
    unawaited(_continue());
    api?.scrobble(song.id, submission: false).ignore();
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
    if (song == null || live != null) return;
    if (_scrobbled == song.id || song.duration == 0) return;
    if (position.inSeconds * 2 >= song.duration) {
      _scrobbled = song.id;
      recordPlay(song, source: _playedFrom);
      api?.scrobble(song.id).ignore();
    }
  }
}

/// A shuffle order in which songs added at the end of the queue play after
/// the others, in their order: the engine's continuation of a shuffled
/// queue, or a song added to it, would otherwise land anywhere, often among
/// the tracks already heard.
class QueueOrder extends DefaultShuffleOrder {
  @override
  void insert(int index, int count) {
    if (index < indices.length) return super.insert(index, count);
    indices.addAll([for (var i = 0; i < count; i++) index + i]);
  }
}

String clock(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

String clockS(int seconds) => clock(Duration(seconds: seconds));

/// "412 MB", "1.2 GB".
String bytesLabel(int bytes) => bytes >= 1 << 30
    ? '${(bytes / (1 << 30)).toStringAsFixed(1)} GB'
    : '${(bytes / (1 << 20)).round()} MB';

/// "9 tracks · 50 min", the canvas' album and playlist meta line; a mix
/// counts [noun]s.
String tracksMeta(int count, int seconds, {String noun = 'track'}) {
  final m = (seconds / 60).round();
  final d = m >= 60 ? '${m ~/ 60} h ${m % 60} min' : '$m min';
  return '$count ${count == 1 ? noun : '${noun}s'} · $d';
}

/// Plays [file] once it is cached, and until then the download that fills it.
// ignore: experimental_member_use
class _CachedSource extends StreamAudioSource {
  _CachedSource(this.url, this.file, this.type, MediaItem tag)
    : super(tag: tag);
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
