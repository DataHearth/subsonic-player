import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'add_music.dart';
import 'album.dart';
import 'app.dart';
import 'settings.dart';
import 'subsonic.dart';
import 'theme.dart';
import 'widgets.dart';

/// A search result, also what "Recent" keeps of the ones that were opened.
class _Hit {
  const _Hit(this.kind, this.id, this.title, this.sub, {this.artId, this.song});

  _Hit.fromJson(Json j)
    : this(
        j['kind'] as String,
        j['id'] as String,
        j['title'] as String,
        j['sub'] as String,
        artId: j['artId'] as String?,
        song: j['song'] as Json?,
      );

  /// 'artist', 'album' or 'song'.
  final String kind;
  final String id, title, sub;
  final String? artId;

  /// The server's JSON of a song: it plays, there is no screen to open.
  final Json? song;

  Json toJson() => {
    'kind': kind,
    'id': id,
    'title': title,
    'sub': sub,
    'artId': ?artId,
    'song': ?song,
  };
}

const _scopes = ['Everything', 'In my library', 'Discover'];
const _library = 1;
const _discover = 2;

/// What the outside search answers `busy` to, and when it asks again.
const _busyRetry = Duration(seconds: 2);
const _outsidePause = Duration(milliseconds: 800);
const _outsideMin = 2;

const _tilePalette = [
  Color(0xFF7A3B2E),
  Color(0xFF1F4E79),
  Color(0xFF4B3A78),
  Color(0xFF2F5D50),
  Color(0xFF6B2D5C),
  Color(0xFF8A5A12),
  Color(0xFF244B5A),
  Color(0xFF5A4A2A),
];

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> with Refresh {
  final _ctl = TextEditingController();
  late Future<List<Genre>> _genres = app.api!.genres(kept: true);

  @override
  void reload() => _genres = app.api!.genres(kept: true);

  late List<_Hit> _recents = _loadRecents();
  Timer? _debounce, _outsideDebounce, _outsideRetry;
  int _scope = 0;
  String? _genre;
  Future<List<_Hit>>? _hits;

  /// The query or genre the outside search was made for, and what it gave. An
  /// answer counts only while [_outsideSeq] is still the number of its request.
  String? _outsideFor;
  MusicSearch? _found;
  String? _outsideError;
  int _outsideSeq = 0;

  @override
  void dispose() {
    _outsideSeq++;
    _debounce?.cancel();
    _outsideDebounce?.cancel();
    _outsideRetry?.cancel();
    _ctl.dispose();
    super.dispose();
  }

  /// Ids mean nothing on another server, so each has its own recents.
  String get _recentsKey => 'recents ${app.api!.id}';

  List<_Hit> _loadRecents() {
    try {
      return [
        for (final h in jsonDecode(app.str(_recentsKey, '[]')) as List)
          _Hit.fromJson(h as Json),
      ];
    } on Object {
      return [];
    }
  }

  void _storeRecents(Iterable<_Hit> list) {
    setState(() => _recents = list.take(8).toList());
    app.setStr(_recentsKey, jsonEncode([for (final h in _recents) h.toJson()]));
  }

  bool _same(_Hit a, _Hit b) => a.kind == b.kind && a.id == b.id;

  void _open(_Hit h) {
    _storeRecents([h, ..._recents.where((r) => !_same(r, h))]);
    switch (h.kind) {
      case 'artist':
        push(context, ArtistScreen(h.id));
      case 'album':
        push(context, AlbumScreen(h.id));
      default:
        app.play([Song.fromJson(h.song!)], from: 'Search');
    }
  }

  _Hit _albumHit(Album a) => _Hit(
    'album',
    a.id,
    a.name,
    ['Album', a.artist, if (a.year != null) a.year].join(' · '),
    artId: a.coverArt,
  );

  void _run(String q) {
    q = q.trim();
    setState(() {
      if (_genre != null || q != _outsideFor) _dropOutside();
      _genre = null;
      _hits = q.isEmpty ? null : _search(q);
    });
  }

  void _dropOutside() {
    _outsideSeq++;
    _outsideRetry?.cancel();
    _outsideFor = null;
    _found = null;
    _outsideError = null;
  }

  /// Searches outside the library for the open genre, else for the text,
  /// unless that is not shown or already done; a failed search is made again.
  void _startOutside() {
    final genre = _genre;
    final q = genre ?? _ctl.text.trim();
    if (!(genre == null ? app.addsMusic : app.findsByGenre) ||
        _scope == _library ||
        (genre == null && q.length < _outsideMin) ||
        (_outsideFor == q && _outsideError == null)) {
      return;
    }
    _outsideRetry?.cancel();
    final seq = ++_outsideSeq;
    setState(() {
      _outsideFor = q;
      _found = null;
      _outsideError = null;
    });
    final api = app.api!;
    _askOutside(
      () => genre == null ? api.searchMusic(q) : api.searchMusicByGenre(q),
      seq,
    );
  }

  Future<void> _askOutside(Future<MusicSearch> Function() ask, int seq) async {
    try {
      final r = await ask();
      if (seq != _outsideSeq) return;
      if (r.busy) {
        _outsideRetry = Timer(_busyRetry, () => _askOutside(ask, seq));
      } else {
        setState(() => _found = r);
      }
    } on SubsonicError catch (e) {
      if (seq == _outsideSeq) setState(() => _outsideError = e.message);
    }
  }

  Future<void> _add(Outside hit) async {
    if (await showAddSheet(context, hit) != true || !mounted) return;
    _dropOutside();
    _startOutside();
  }

  Future<List<_Hit>> _search(String q) async {
    final r = await app.api!.search(q);
    return [
      for (final a in r.artists)
        _Hit('artist', a.id, a.name, 'Artist', artId: a.coverArt),
      for (final a in r.albums) _albumHit(a),
      for (final s in r.songs)
        _Hit(
          'song',
          s.id,
          s.title,
          'Song · ${s.artist}',
          artId: s.coverArt,
          song: s.json,
        ),
    ];
  }

  Future<List<_Hit>> _byGenre(String name) async => [
    for (final a in await app.api!.albums('byGenre', genre: name, size: 100))
      _albumHit(a),
  ];

  void _pickGenre(String name) {
    _ctl.clear();
    _outsideDebounce?.cancel();
    setState(() {
      _dropOutside();
      _genre = name;
      _hits = _byGenre(name);
    });
    _startOutside();
  }

  void _clear() {
    _ctl.clear();
    _outsideDebounce?.cancel();
    setState(() {
      _dropOutside();
      _genre = null;
      _hits = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final searching = _hits != null;
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Expanded(child: Text('Search', style: hTitle(t))),
                      Transform.translate(
                        offset: const Offset(10, 0),
                        child: IconTap(
                          Icons.settings_outlined,
                          label: 'Settings',
                          size: 22,
                          onTap: () => push(context, const SettingsScreen()),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: t.s2,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.search_rounded, size: 20, color: t.tx2),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _ctl,
                          textInputAction: TextInputAction.search,
                          autocorrect: false,
                          style: ts(16, 400, color: t.tx),
                          cursorColor: t.ac,
                          decoration: InputDecoration.collapsed(
                            hintText: 'Artists, albums, tracks',
                            hintStyle: ts(16, 400, color: t.tx2),
                          ),
                          onChanged: (q) {
                            _debounce?.cancel();
                            _debounce = Timer(
                              const Duration(milliseconds: 300),
                              () => _run(q),
                            );
                            _outsideDebounce?.cancel();
                            _outsideDebounce = Timer(
                              _outsidePause,
                              _startOutside,
                            );
                          },
                          onSubmitted: (q) {
                            _debounce?.cancel();
                            _outsideDebounce?.cancel();
                            _run(q);
                            _startOutside();
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                ListenableBuilder(
                  listenable: app,
                  builder: (context, _) => Row(
                    children: [
                      for (var i = 0; i < _scopes.length; i++)
                        if (i != _discover || app.addsMusic) ...[
                          if (i > 0) const SizedBox(width: 8),
                          UtChip(
                            _scopes[i],
                            on: _scope == i,
                            onTap: () {
                              setState(() => _scope = i);
                              _startOutside();
                            },
                          ),
                        ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                if (searching) _results(t) else _recentsSection(t),
              ],
            ),
          ),
        ),
        if (!searching) ..._browse(t),
      ],
    );
  }

  Widget _results(UT t) {
    final discover = _scope == _discover && app.addsMusic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _genre ?? 'Results',
                style: ts(15, 700, color: t.tx),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Tap(
              onTap: _clear,
              child: Container(
                height: 44,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text('Clear', style: ts(14, 600, color: t.acTx)),
              ),
            ),
          ],
        ),
        if (!discover)
          Loader<List<_Hit>>(
            future: _hits!,
            builder: (context, hits) => hits.isEmpty
                ? _empty(t)
                : Column(
                    children: [
                      for (final h in hits) _HitRow(h, onTap: () => _open(h)),
                    ],
                  ),
          ),
        if (discover ||
            (_scope != _library &&
                (_genre == null ? app.addsMusic : app.findsByGenre)))
          _outside(t, heading: !discover),
      ],
    );
  }

  Widget _outside(UT t, {required bool heading}) {
    final genre = _genre;
    final q = _ctl.text.trim();
    final found = _found;
    final hits = [
      for (final h in [...?found?.artists, ...?found?.albums, ...?found?.songs])
        if (genre == null || h.state != 'library') h,
    ];
    String? message;
    if (genre != null && !app.findsByGenre) {
      message = 'Your server can’t look for new music by genre yet.';
    } else if (genre == null && q.length < _outsideMin) {
      message = 'Type at least $_outsideMin characters.';
    } else if (_outsideError != null) {
      message = _outsideError;
    } else if (found != null && hits.isEmpty) {
      message = genre == null
          ? 'Nothing outside your library matches “$q”.'
          : 'Nothing outside your library in “$genre”.';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (heading)
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 6),
            child: Text('Not in your library', style: ts(15, 700, color: t.tx)),
          ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              message,
              style: ts(14, 400, color: t.tx2, height: 1.45),
            ),
          )
        else if (found == null)
          const UtSpinner()
        else
          for (final h in hits) _OutsideRow(h, onTap: () => _add(h)),
      ],
    );
  }

  Widget _empty(UT t) => Container(
    margin: const EdgeInsets.symmetric(vertical: 8),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: t.s1,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      'No matches here. Try “Everything” or another word.',
      textAlign: TextAlign.center,
      style: ts(14, 400, color: t.tx2, height: 1.45),
    ),
  );

  Widget _recentsSection(UT t) {
    if (_recents.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('Recent', style: ts(15, 700, color: t.tx)),
          ),
          for (final h in _recents)
            _HitRow(
              h,
              onTap: () => _open(h),
              onRemove: () => _storeRecents(_recents.where((r) => r != h)),
            ),
        ],
      ),
    );
  }

  List<Widget> _browse(UT t) => [
    SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      sliver: SliverToBoxAdapter(
        child: Text('Browse', style: ts(15, 700, color: t.tx)),
      ),
    ),
    FutureBuilder<List<Genre>>(
      future: _genres,
      builder: (context, snap) {
        final genres = [
          for (final g in snap.data ?? const <Genre>[])
            if (g.name.isNotEmpty) g.name,
        ];
        if (genres.isEmpty) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Text(
                snap.hasError
                    ? '${snap.error}'
                    : snap.hasData
                    ? 'This server has no genres.'
                    : 'Loading…',
                style: ts(14, 400, color: t.tx2),
              ),
            ),
          );
        }
        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: 96,
            ),
            itemCount: genres.length,
            itemBuilder: (context, i) => _GenreTile(
              genres[i],
              _tilePalette[genres[i].codeUnits.fold(0, (a, b) => a + b) %
                  _tilePalette.length],
              () => _pickGenre(genres[i]),
            ),
          ),
        );
      },
    ),
  ];
}

class _GenreTile extends StatelessWidget {
  const _GenreTile(this.name, this.bg, this.onTap);
  final String name;
  final Color bg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: ColoredBox(
        color: bg,
        child: Stack(
          children: [
            Positioned(
              right: -14,
              bottom: -14,
              child: Transform.rotate(
                angle: 22 * 3.1415926 / 180,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: const Color(0x2EFFFFFF),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Align(
                alignment: Alignment.topLeft,
                child: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: ts(16, 700, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _HitRow extends StatelessWidget {
  const _HitRow(this.hit, {required this.onTap, this.onRemove});
  final _Hit hit;
  final VoidCallback onTap;

  /// Set on a recent: the cross that forgets it.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return MediaRow(
      onTap: onTap,
      leading: Cover(
        hit.artId,
        size: 48,
        radius: hit.kind == 'artist' ? 24 : 4,
        icon: hit.kind == 'artist'
            ? Icons.person_rounded
            : Icons.music_note_rounded,
      ),
      title: hit.title,
      sub: hit.sub,
      labelGap: 3,
      trailing: [
        if (onRemove != null)
          IconTap(
            Icons.close_rounded,
            label: 'Remove ${hit.title}',
            size: 18,
            color: UT.of(context).tx3,
            onTap: onRemove,
          ),
      ],
    );
  }
}

const _typeLabels = {
  'ep': 'EP',
  'single': 'Single',
  'compilation': 'Compilation',
  'live': 'Live',
};

/// A hit of the search outside the library: "+" adds it, or the row says it
/// is there already.
class _OutsideRow extends StatelessWidget {
  const _OutsideRow(this.hit, {required this.onTap});
  final Outside hit;
  final VoidCallback onTap;

  String get _sub => switch (hit.kind) {
    'artist' => ['Artist', if (hit.sub.isNotEmpty) hit.sub].join(' · '),
    'album' => [
      _typeLabels[hit.sub] ?? 'Album',
      hit.artist,
      ?hit.year,
    ].join(' · '),
    _ => ['Track', hit.artist, hit.album].join(' · '),
  };

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final artist = hit.kind == 'artist';
    return MediaRow(
      onTap: hit.addable ? onTap : null,
      leading: Cover(
        hit.coverArt,
        size: 48,
        radius: artist ? 24 : 4,
        icon: artist ? Icons.person_rounded : Icons.music_note_rounded,
      ),
      title: hit.title,
      sub: _sub,
      labelGap: 3,
      trailing: [
        if (hit.state == 'none')
          IconTap(
            Icons.add_rounded,
            label: 'Add ${hit.title} to Streamline',
            size: 22,
            color: t.acTx,
            onTap: onTap,
          )
        else
          Text(
            hit.state == 'library' ? 'In your library' : 'Requested',
            style: ts(12, 600, color: t.tx2),
          ),
      ],
    );
  }
}
