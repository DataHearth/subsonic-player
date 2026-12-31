import 'package:material_ui/material_ui.dart';

import 'album.dart';
import 'app.dart';
import 'offline.dart';
import 'playlist.dart';
import 'settings.dart';
import 'sheets.dart';
import 'subsonic.dart';
import 'theme.dart';
import 'unwired.dart';
import 'widgets.dart';

enum _Kind { playlist, radio, album, artist }

class _Item {
  const _Item(
    this.i,
    this.kind,
    this.title,
    this.sub,
    this.onTap, {
    this.artId,
    this.pinned = false,
    this.liked = false,
    this.radio = false,
    this.look,
    this.played,
    this.created,
    this.dlKey,
    this.station,
  });
  final int i;
  final _Kind kind;
  final String title, sub;
  final VoidCallback onTap;
  final String? artId;
  final bool pinned, liked, radio;

  /// A mix or tuned radio, drawn as its coloured tile.
  final MixLook? look;
  final DateTime? played, created;

  /// Key of the [Pack] this item is downloaded as, for those that can be.
  final String? dlKey;

  /// The internet radio station this item is, which can be changed.
  final Station? station;
  bool get downloaded => dlKey != null && app.isDownloaded(dlKey!);
}

DateTime? _latest(DateTime? a, DateTime? b) =>
    a == null || (b != null && b.isAfter(a)) ? b : a;

const _chips = [
  'All',
  'Playlists',
  'Radios',
  'Albums',
  'Artists',
  'Downloaded',
];
const _sortNames = [
  'Recently played',
  'Recently added',
  'Alphabetical',
  'Creator',
];
const _radioBg = Color(0xFF2B5C8A);

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> with Refresh {
  late Future<List<_Item>> _items = _load();

  @override
  void reload() => _items = _load()..ignore();

  /// What of the engine the list was loaded with: the engine is known only
  /// after the screen opens, can come or go while it is open, and makes new
  /// mixes for a new discovery level.
  (bool, bool, int?)? _gates;
  (bool, bool, int?) get _gatesNow =>
      (app.has('mixes'), app.has('radios'), app.engine?.prefs.discovery);

  int _chip = 0;
  int _sort = 0;
  bool _grid = false;
  bool _searchOpen = false;
  String _query = '';

  Future<void> _openPlaylist(Widget screen) async {
    final deleted = await push<bool>(context, screen);
    if (deleted == true && mounted) setState(() => _items = _load());
  }

  /// What is on the device, for when the server is out of reach.
  List<_Item> _offline() => [
    for (final (i, p) in app.packs.indexed)
      _Item(
        i,
        p.kind == 'Album' ? _Kind.album : _Kind.playlist,
        p.title,
        '${p.kind} · downloaded',
        switch (p.key.split(':')) {
          ['album', final id] => () => push(context, AlbumScreen(id)),
          ['playlist', final id] => () => _openPlaylist(
            PlaylistScreen.server(id),
          ),
          ['liked'] => () => push(context, const PlaylistScreen.liked()),
          _ => () => app.play(p.songs, from: p.title, source: p.key),
        },
        artId: p.coverArt,
        liked: p.key == 'liked',
        played: app.playedAt(p.key),
        dlKey: p.key,
      ),
  ];

  Future<List<_Item>> _load() async {
    final api = app.api!;
    _gates = _gatesNow;
    final List<List<Object>> r;
    try {
      r = await Future.wait<List<Object>>([
        api.playlists(kept: true),
        api.albums('alphabeticalByName', size: 500, kept: true),
        api.artists(kept: true),
        api.stations(kept: true).catchError((Object _) => <Station>[]),
        if (app.has('mixes'))
          api.mixes().catchError((Object _) => <ServerMix>[])
        else
          Future.value(<ServerMix>[]),
      ]);
    } on SubsonicError {
      if (app.packs.isEmpty) rethrow;
      return _offline();
    }
    final playlists = r[0] as List<Playlist>;
    final albums = r[1] as List<Album>;
    final artists = r[2] as List<Artist>;
    final stations = r[3] as List<Station>;
    final daily = r[4] as List<ServerMix>;
    var i = 0;
    return [
      _Item(
        i++,
        _Kind.playlist,
        'Liked songs',
        'Playlist · Your starred songs',
        () => push(context, const PlaylistScreen.liked()),
        pinned: true,
        liked: true,
        played: app.playedAt('liked'),
        dlKey: 'liked',
      ),
      for (final p in playlists)
        _Item(
          i++,
          _Kind.playlist,
          p.name,
          'Playlist · ${p.songCount} ${p.songCount == 1 ? 'song' : 'songs'}',
          () => _openPlaylist(PlaylistScreen.server(p.id)),
          artId: p.coverArt,
          played: app.playedAt('playlist:${p.id}'),
          dlKey: 'playlist:${p.id}',
        ),
      for (final s in stations)
        _Item(
          i++,
          _Kind.radio,
          s.name,
          'Live radio',
          () => app.playStation(s, stations),
          played: app.playedAt('station:${s.id}'),
          radio: true,
          station: s,
        ),
      for (final (m, look) in daily.map((m) => (m, MixLook.of(m))))
        _Item(
          i++,
          _Kind.playlist,
          m.name,
          '${look.eyebrow} · ${m.subtitle}',
          () => push(context, PlaylistScreen.serverMix(m)),
          look: look,
          played: app.playedAt('mix:${m.id}'),
        ),
      // UNWIRED: the tuned radios are the sample ones of the home.
      if (app.has('radios'))
        for (final m in mixes)
          _Item(
            i++,
            _Kind.radio,
            m.name,
            'Radio · ${m.who}',
            () => push(context, PlaylistScreen.mix(m)),
            look: m.look,
            played: app.playedAt('mix:${m.id}'),
          ),
      for (final a in albums)
        _Item(
          i++,
          _Kind.album,
          a.name,
          'Album · ${a.artist}',
          () => push(context, AlbumScreen(a.id)),
          artId: a.coverArt,
          played: _latest(a.played, app.playedAt(a.id)),
          created: a.created,
          dlKey: 'album:${a.id}',
        ),
      for (final a in artists)
        _Item(
          i++,
          _Kind.artist,
          a.name,
          'Artist',
          () => push(context, ArtistScreen(a.id)),
          artId: a.coverArt,
          played: app.playedAt(a.id),
        ),
    ];
  }

  bool get _onRadios => _chips[_chip] == 'Radios';

  Future<void> _create() async {
    if (_onRadios) return showStationSheet(context);
    if (await showCreateSheet(context) == true && mounted) {
      setState(() => _items = _load());
    }
  }

  List<_Item> _visible(List<_Item> all) {
    final q = _searchOpen ? _query.trim().toLowerCase() : '';
    final list = [
      for (final it in all)
        if (switch (_chip) {
              0 => true,
              1 => it.kind == _Kind.playlist,
              2 => it.kind == _Kind.radio,
              3 => it.kind == _Kind.album,
              4 => it.kind == _Kind.artist,
              _ => it.downloaded,
            } &&
            (q.isEmpty || '${it.title} ${it.sub}'.toLowerCase().contains(q)))
          it,
    ];
    int later(DateTime? a, DateTime? b) => a == null && b == null
        ? 0
        : a == null
        ? 1
        : b == null
        ? -1
        : b.compareTo(a);
    // ponytail: only albums have a play date on the server; the rest is
    // dated by this device's history, so plays made elsewhere don't count.
    list.sort((a, b) {
      final c = switch (_sort) {
        0 => later(a.played, b.played),
        1 => later(a.created, b.created),
        2 => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        _ => a.sub.toLowerCase().compareTo(b.sub.toLowerCase()),
      };
      return c != 0
          ? c
          : _sort == 3
          ? a.title.toLowerCase().compareTo(b.title.toLowerCase())
          : a.i.compareTo(b.i);
    });
    return [...list.where((e) => e.pinned), ...list.where((e) => !e.pinned)];
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    // Listens to the app: the downloads change under the list.
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        if (_gates != _gatesNow) _items = _load();
        return _scroll(t);
      },
    );
  }

  Widget _scroll(UT t) {
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: _header(t)),
        FutureBuilder<List<_Item>>(
          future: _items,
          builder: (context, snap) {
            if (snap.hasError) {
              return _message(t, '${snap.error}');
            }
            if (!snap.hasData) {
              return SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: t.ac,
                      ),
                    ),
                  ),
                ),
              );
            }
            final items = _visible(snap.data!);
            if (items.isEmpty) {
              return _message(
                t,
                _chip == 5
                    ? 'Nothing downloaded yet.'
                    : _query.trim().isNotEmpty && _searchOpen
                    ? 'Nothing in your library matches “${_query.trim()}”. Try Search to look outside it.'
                    : 'Nothing here yet.',
              );
            }
            return SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: _grid ? _gridOf(items) : _listOf(items),
            );
          },
        ),
      ],
    );
  }

  Widget _message(UT t, String text) => SliverToBoxAdapter(
    child: Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: t.s1,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: ts(14, 400, color: t.tx2, height: 1.45),
      ),
    ),
  );

  Widget _header(UT t) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                const ProfileAvatar(),
                const SizedBox(width: 8),
                Expanded(child: Text('Library', style: hTitle(t))),
                const SizedBox(width: 8),
                IconTap(
                  Icons.search_rounded,
                  label: 'Search library',
                  size: 22,
                  color: _searchOpen ? t.acTx : t.tx,
                  onTap: () => setState(() {
                    _searchOpen = !_searchOpen;
                    if (!_searchOpen) _query = '';
                  }),
                ),
                IconTap(
                  Icons.add_rounded,
                  label: _onRadios ? 'Add a station' : 'Create playlist',
                  size: 22,
                  onTap: _create,
                ),
                IconTap(
                  Icons.settings_outlined,
                  label: 'Settings',
                  size: 22,
                  onTap: () => push(context, const SettingsScreen()),
                ),
              ],
            ),
          ),
          if (_searchOpen) ...[
            const SizedBox(height: 16),
            Container(
              height: 44,
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: t.s2,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 18, color: t.tx2),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      autofocus: true,
                      autocorrect: false,
                      style: ts(16, 400, color: t.tx),
                      cursorColor: t.ac,
                      decoration: InputDecoration.collapsed(
                        hintText: 'Search your library',
                        hintStyle: ts(16, 400, color: t.tx2),
                      ),
                      onChanged: (q) => setState(() => _query = q),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (var i = 0; i < _chips.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  UtChip(
                    _chips[i],
                    on: _chip == i,
                    onTap: () => setState(() => _chip = i),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Tap(
                  label: 'Sort by ${_sortNames[_sort]}, tap to change',
                  onTap: () =>
                      setState(() => _sort = (_sort + 1) % _sortNames.length),
                  child: SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        Icon(Icons.sort_rounded, size: 16, color: t.tx2),
                        const SizedBox(width: 6),
                        Text(
                          _sortNames[_sort],
                          style: ts(13, 600, color: t.tx2),
                        ),
                      ],
                    ),
                  ),
                ),
                IconTap(
                  _grid ? Icons.view_list_rounded : Icons.grid_view_rounded,
                  label: _grid ? 'Show as list' : 'Show as grid',
                  size: 18,
                  color: t.tx2,
                  onTap: () => setState(() => _grid = !_grid),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _listOf(List<_Item> items) => SliverList.builder(
    itemCount: items.length,
    itemBuilder: (context, i) => _Tile(items[i], grid: false),
  );

  Widget _gridOf(List<_Item> items) => SliverLayoutBuilder(
    builder: (context, c) => SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 16,
        mainAxisExtent: (c.crossAxisExtent - 12) / 2 + 50,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) => _Tile(items[i], grid: true),
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.it, {required this.grid});
  final _Item it;
  final bool grid;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final round = it.kind == _Kind.artist;
    final radius = grid ? (round ? 100.0 : 8.0) : (round ? 30.0 : 6.0);
    final iconSize = grid ? 48.0 : 24.0;
    final Widget art;
    final mix = it.look;
    if (mix != null) {
      art = ColoredBox(
        color: mix.bg,
        child: MixBackdrop(
          mix,
          unit: 6,
          fill: 0.6,
          child: Center(
            child: mix.n != null
                ? Text(
                    mix.n!,
                    style: ts(
                      iconSize,
                      800,
                      display: true,
                      height: 1,
                      color: mix.ink,
                    ),
                  )
                : mix.icon != null
                ? Icon(mix.icon, size: iconSize + 2, color: mix.ink)
                : null,
          ),
        ),
      );
    } else if (it.liked) {
      art = ColoredBox(
        color: t.ac,
        child: Center(
          child: Icon(Icons.favorite_rounded, size: iconSize, color: t.onAc),
        ),
      );
    } else if (it.radio) {
      art = ColoredBox(
        color: _radioBg,
        child: Center(
          child: Icon(
            Icons.graphic_eq_rounded,
            size: iconSize + 2,
            color: Colors.white,
          ),
        ),
      );
    } else {
      art = Cover(
        it.artId,
        radius: 0,
        icon: it.kind == _Kind.playlist
            ? Icons.queue_music_rounded
            : round
            ? Icons.person_rounded
            : Icons.music_note_rounded,
      );
    }
    final cover = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: art,
    );
    final station = it.station;
    final more = station == null
        ? null
        : IconTap(
            Icons.more_vert_rounded,
            label: 'Options for ${station.name}',
            size: 20,
            box: 40,
            color: t.tx3,
            onTap: () => showStationMoreSheet(context, station),
          );
    if (grid) {
      return Tap(
        onTap: it.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(aspectRatio: 1, child: cover),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TwoLine(
                    it.title,
                    it.sub,
                    size: 14,
                    gap: 6,
                    downloaded: it.downloaded,
                  ),
                ),
                ?more,
              ],
            ),
          ],
        ),
      );
    }
    return MediaRow(
      onTap: it.onTap,
      minHeight: 72,
      leading: SizedBox(width: 60, height: 60, child: cover),
      title: it.title,
      sub: it.sub,
      labelGap: 4,
      downloaded: it.downloaded,
      trailing: [?more],
    );
  }
}
