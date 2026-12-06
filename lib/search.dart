import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'album.dart';
import 'app.dart';
import 'settings.dart';
import 'subsonic.dart';
import 'theme.dart';
import 'widgets.dart';

class _Hit {
  const _Hit(
    this.title,
    this.sub,
    this.onTap, {
    this.artId,
    this.round = false,
  });
  final String title, sub;
  final String? artId;
  final bool round;
  final VoidCallback onTap;
}

const _scopes = ['Everything', 'In my library', 'Discover'];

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

class _SearchScreenState extends State<SearchScreen> {
  final _ctl = TextEditingController();
  late final Future<List<Genre>> _genres = app.api!.genres();
  late List<String> _recents = _loadRecents();
  Timer? _debounce;
  int _scope = 0;
  String? _genre;
  Future<List<_Hit>>? _hits;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctl.dispose();
    super.dispose();
  }

  List<String> _loadRecents() {
    try {
      return [
        for (final q
            in jsonDecode(app.str('recentSearches', '[]')) as List<dynamic>)
          q as String,
      ];
    } on Object {
      return [];
    }
  }

  void _storeRecents(List<String> list) {
    setState(() => _recents = list);
    app.setStr('recentSearches', jsonEncode(list));
  }

  void _remember(String q) {
    q = q.trim();
    if (q.isEmpty) return;
    _storeRecents([q, ..._recents.where((r) => r != q)].take(8).toList());
  }

  void _run(String q) {
    q = q.trim();
    setState(() {
      _genre = null;
      _hits = q.isEmpty ? null : _search(q);
    });
  }

  Future<List<_Hit>> _search(String q) async {
    final r = await app.api!.search(q);
    return [
      for (final a in r.artists)
        _Hit(
          a.name,
          'Artist',
          () {
            _remember(q);
            push(context, ArtistScreen(a.id));
          },
          artId: a.coverArt,
          round: true,
        ),
      for (final a in r.albums)
        _Hit(
          a.name,
          ['Album', a.artist, if (a.year != null) a.year].join(' · '),
          () {
            _remember(q);
            push(context, AlbumScreen(a.id));
          },
          artId: a.coverArt,
        ),
      for (final s in r.songs)
        _Hit(s.title, 'Song · ${s.artist}', () {
          _remember(q);
          app.play([s], from: 'Search');
        }, artId: s.coverArt),
    ];
  }

  Future<List<_Hit>> _byGenre(String name) async => [
    for (final a in await app.api!.albums('byGenre', genre: name, size: 100))
      _Hit(
        a.name,
        ['Album', a.artist, if (a.year != null) a.year].join(' · '),
        () => push(context, AlbumScreen(a.id)),
        artId: a.coverArt,
      ),
  ];

  void _pickGenre(String name) {
    _ctl.clear();
    setState(() {
      _genre = name;
      _hits = _byGenre(name);
    });
  }

  void _clear() {
    _ctl.clear();
    setState(() {
      _genre = null;
      _hits = null;
    });
  }

  void _useRecent(String q) {
    _ctl.text = q;
    _ctl.selection = TextSelection.collapsed(offset: q.length);
    _run(q);
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final searching = _hits != null;
    return CustomScrollView(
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
                          },
                          onSubmitted: (q) {
                            _debounce?.cancel();
                            _remember(q);
                            _run(q);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    for (var i = 0; i < _scopes.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      UtChip(
                        _scopes[i],
                        on: _scope == i,
                        onTap: () => setState(() => _scope = i),
                      ),
                    ],
                  ],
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
    // UNWIRED: "Discover" (music outside the library) has no data source, and
    // "Everything" can only cover the library: search3 searches nothing else.
    final discover = _scope == 2;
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
        if (discover)
          _empty(t)
        else
          Loader<List<_Hit>>(
            future: _hits!,
            builder: (context, hits) => hits.isEmpty
                ? _empty(t)
                : Column(children: [for (final h in hits) _HitRow(h)]),
          ),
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

  // UNWIRED: the canvas lists recently opened artists, songs and albums with
  // their covers; only the text of recent searches is kept.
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
          for (final q in _recents)
            MediaRow(
              onTap: () => _useRecent(q),
              leading: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: t.s3,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Icon(Icons.history_rounded, color: t.tx3),
              ),
              title: q,
              sub: 'Recent search',
              labelGap: 3,
              trailing: [
                IconTap(
                  Icons.close_rounded,
                  label: 'Remove $q',
                  size: 18,
                  color: t.tx3,
                  onTap: () =>
                      _storeRecents([..._recents.where((r) => r != q)]),
                ),
              ],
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
            if (g.name.isNotEmpty) g,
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
              genres[i].name,
              _tilePalette[genres[i].name.codeUnits.fold(0, (a, b) => a + b) %
                  _tilePalette.length],
              () => _pickGenre(genres[i].name),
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
  const _HitRow(this.hit);
  final _Hit hit;

  @override
  Widget build(BuildContext context) {
    return MediaRow(
      onTap: hit.onTap,
      leading: Cover(hit.artId, size: 48, radius: hit.round ? 24 : 4),
      title: hit.title,
      sub: hit.sub,
      labelGap: 3,
    );
  }
}
