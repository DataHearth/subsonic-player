import 'package:material_ui/material_ui.dart';

import 'album.dart';
import 'app.dart';
import 'playlist.dart';
import 'settings.dart';
import 'sheets.dart';
import 'subsonic.dart';
import 'theme.dart';
import 'unwired.dart';
import 'widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with Refresh {
  late Future<List<Album>> _recent = _recentAlbums();

  /// Asked when their section is first built, as the engine is known only
  /// after the screen opens.
  Future<List<ServerMix>>? _mixes;
  Future<List<Album>>? _rediscovered;

  /// What any Subsonic server can list: the page is not left empty without an
  /// engine, nor with one that knows nothing of the user yet.
  static const _plain = [
    ('Recently added', 'New in your library', 'newest'),
    ('Most played', 'Your regulars', 'frequent'),
    ('Random picks', 'From your library', 'random'),
  ];
  late List<Future<List<Album>>> _albums = _plainAlbums();

  List<Future<List<Album>>> _plainAlbums() => [
    for (final (_, _, type) in _plain)
      app.api!.albums(type, size: 10, kept: type != 'random')..ignore(),
  ];

  Future<List<Album>> _recentAlbums() async {
    final recent = await app.api!.albums('recent', size: 5, kept: true);
    return recent.isEmpty
        ? app.api!.albums('newest', size: 5, kept: true)
        : recent;
  }

  @override
  void reload() {
    _recent = _recentAlbums()..ignore();
    _mixes = null;
    _rediscovered = null;
    _albums = _plainAlbums();
  }

  /// Mixes are made for a discovery level: a new level makes new ones.
  Future<void> _setDiscovery(int level) async {
    await app.setDiscovery(level);
    if (mounted && app.engine?.prefs.discovery == level) {
      setState(() => _mixes = null);
    }
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    // Listens to the app: the engine, which gates most sections, is known
    // only after the screen opens.
    return ListenableBuilder(
      listenable: app,
      // Not a ListView: it drops a section scrolled out of view, and the
      // section comes back as a spinner of another height for a frame, which
      // jumps.
      builder: (context, _) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 12, 0),
              child: Row(
                children: [
                  const ProfileAvatar(),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_greeting, style: hTitle(t))),
                  IconTap(
                    Icons.settings_outlined,
                    label: 'Settings',
                    size: 22,
                    onTap: () => push(context, const SettingsScreen()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            _quick(t),
            if (app.has('preferences')) ...[
              const SizedBox(height: 28),
              _discovery(t),
            ],
            if (app.has('mixes') || app.has('radios')) _madeForYou(t),
            if (app.has('outside')) ...[
              const SizedBox(height: 28),
              _newToYou(t),
            ],
            if (app.has('rediscover')) _rediscover(t),
            for (final (i, (title, hint, _)) in _plain.indexed)
              _albumRow(t, title, hint, _albums[i]),
          ],
        ),
      ),
    );
  }

  Widget _quick(UT t) {
    Widget tiles(BuildContext context, List<Album> albums) => GridView.count(
      crossAxisCount: 2,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      mainAxisExtent: 56,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _QuickTile(
          title: 'Liked songs',
          onTap: () => push(context, const PlaylistScreen.liked()),
          leading: Container(
            color: t.ac,
            alignment: Alignment.center,
            child: Icon(Icons.favorite_rounded, size: 18, color: t.onAc),
          ),
        ),
        for (final a in albums)
          _QuickTile(
            title: a.name,
            onTap: () => push(context, AlbumScreen(a.id)),
            leading: Cover(a.coverArt, size: 56, radius: 0),
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Loader<List<Album>>(
        future: _recent,
        builder: tiles,
        failed: (context, message) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [tiles(context, const []), message],
        ),
      ),
    );
  }

  Widget _discovery(UT t) {
    final level = app.engine!.prefs.discovery.clamp(0, 4);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.s1,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Discovery', style: ts(15, 700, color: t.tx)),
              Text(_discoveryLabels[level], style: ts(13, 600, color: t.acTx)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < 5; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Tap(
                    label: _discoveryLabels[i],
                    onTap: () => _setDiscovery(i),
                    child: SizedBox(
                      height: 36,
                      child: Center(
                        child: AnimatedContainer(
                          duration: Duration(milliseconds: 100 + i * 15),
                          height: 8,
                          decoration: BoxDecoration(
                            color: i <= level ? t.ac : t.s3,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          DefaultTextStyle(
            style: ts(12, 400, color: t.tx3),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Familiar'),
                Text('${_discoveryPcts[level]} new to you'),
                const Text('New'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(UT t, String title, [String? hint]) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(title, style: hSection(t)),
        if (hint != null) Text(hint, style: ts(12, 400, color: t.tx3)),
      ],
    ),
  );

  Widget _hList(List<Widget> children) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          children[i],
        ],
      ],
    ),
  );

  /// The album card of the canvas's "New to you", for albums of the library.
  Widget _albumRow(
    UT t,
    String title,
    String hint,
    Future<List<Album>> future,
  ) => IfAny<Album>(
    future: future,
    builder: (context, albums) => Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(t, title, hint),
          const SizedBox(height: 12),
          _hList([
            for (final a in albums)
              Tap(
                onTap: () => push(context, AlbumScreen(a.id)),
                child: SizedBox(
                  width: 148,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Cover(a.coverArt, size: 148, radius: 8),
                      const SizedBox(height: 6),
                      Text(
                        a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ts(14, 700, color: t.tx),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        a.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ts(12, 400, color: t.tx2),
                      ),
                    ],
                  ),
                ),
              ),
          ]),
        ],
      ),
    ),
  );

  // UNWIRED: tuned radios are fake; see `mixes` in unwired.dart.
  Widget _madeForYou(UT t) => FutureBuilder<List<ServerMix>>(
    future: app.has('mixes') ? (_mixes ??= app.api!.mixes()) : null,
    builder: (context, snap) {
      final tiles = [
        if (app.has('mixes') && !snap.hasError)
          for (final m in [
            ...?snap.data?.where((m) => m.kind != 'listening'),
            ...?snap.data?.where((m) => m.kind == 'listening'),
          ])
            _mixTile(
              t,
              MixLook.of(m),
              m.name,
              m.subtitle,
              PlaylistScreen.serverMix(m),
            ),
        if (app.has('radios'))
          for (final m in mixes)
            _mixTile(t, m.look, m.name, m.who, PlaylistScreen.mix(m)),
      ];
      if (tiles.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(t, 'Made for you', 'Mixes and radios'),
            const SizedBox(height: 12),
            _hList(tiles),
          ],
        ),
      );
    },
  );

  Widget _mixTile(UT t, MixLook look, String name, String who, Widget screen) =>
      Tap(
        onTap: () => push(context, screen),
        child: SizedBox(
          width: 148,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 148,
                height: 148,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: look.bg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: MixBackdrop(
                  look,
                  unit: 10,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          look.eyebrow.toUpperCase(),
                          style: ts(11, 700, color: look.ink, spacing: 1.2),
                        ),
                        if (look.n != null)
                          Text(
                            look.n!,
                            style: ts(
                              56,
                              800,
                              color: look.ink,
                              display: true,
                              height: 0.9,
                            ),
                          )
                        else if (look.icon != null)
                          Icon(look.icon, size: 44, color: look.ink),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(name, style: ts(14, 700, color: t.tx)),
              const SizedBox(height: 6),
              Text(who, style: ts(12, 400, color: t.tx2, height: 1.35)),
            ],
          ),
        ),
      );

  // UNWIRED: albums outside the library are fake; see `freshAlbums` in
  // unwired.dart. Preview and open have nothing behind them.
  Widget _newToYou(UT t) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _header(t, 'New to you', 'Not in your library'),
      const SizedBox(height: 12),
      _hList([
        for (final f in freshAlbums)
          SizedBox(
            width: 148,
            child: Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tap(
                      onTap: () => unwired('Open ${f.title}'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FlatArt(f.bg, f.fg, size: 148, radius: 8),
                          const SizedBox(height: 6),
                          Text(
                            f.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(14, 700, color: t.tx),
                          ),
                          const SizedBox(height: 6),
                          Text(f.artist, style: ts(12, 400, color: t.tx2)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.auto_awesome_rounded,
                            size: 12,
                            color: t.acTx,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            f.why,
                            style: ts(11.5, 400, color: t.acTx, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Positioned(
                  right: 8,
                  top: 96,
                  child: Tap(
                    label: 'Preview ${f.title}',
                    onTap: () => unwired('Preview ${f.title}'),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: t.ac,
                        shape: BoxShape.circle,
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x4D000000),
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.play_arrow_rounded,
                        size: 22,
                        color: t.onAc,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ]),
    ],
  );

  Widget _rediscover(UT t) => IfAny<Album>(
    future: _rediscovered ??= app.api!.rediscover(),
    builder: (context, albums) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Rediscover', style: hSection(t)),
          const SizedBox(height: 12),
          for (final a in albums)
            Container(
              constraints: const BoxConstraints(minHeight: 64),
              margin: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Expanded(
                    child: MediaRow(
                      onTap: () => push(context, AlbumScreen(a.id)),
                      minHeight: 64,
                      leading: Cover(a.coverArt, size: 56, radius: 6),
                      title: a.name,
                      sub: switch (app.playedAt(a.id)) {
                        null => a.artist,
                        // The engine leaves out when it was played; this
                        // device knows its own plays.
                        final at => '${a.artist} · Last played ${_ago(at)}',
                      },
                      labelGap: 3,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Tap(
                    label: 'Play ${a.name}',
                    onTap: () => app.playAlbum(a.id),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: t.line),
                      ),
                      child: Icon(
                        Icons.play_arrow_rounded,
                        size: 18,
                        color: t.tx,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

const _discoveryLabels = [
  'Mostly favourites',
  'Comfort zone',
  'Balanced',
  'Adventurous',
  'Uncharted',
];
const _discoveryPcts = ['5 %', '15 %', '30 %', '50 %', '75 %'];

String _ago(DateTime d) {
  final days = DateTime.now().difference(d).inDays;
  if (days < 1) return 'today';
  if (days < 30) return '$days ${days == 1 ? 'day' : 'days'} ago';
  if (days < 365) {
    final m = days ~/ 30;
    return '$m ${m == 1 ? 'month' : 'months'} ago';
  }
  final y = days ~/ 365;
  return '$y ${y == 1 ? 'year' : 'years'} ago';
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.title,
    required this.onTap,
    required this.leading,
  });
  final String title;
  final VoidCallback onTap;
  final Widget leading;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Tap(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: ColoredBox(
          color: t.s2,
          child: Row(
            children: [
              SizedBox(width: 56, height: 56, child: leading),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: ts(13, 600, color: t.tx, height: 1.25),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FlatArt extends StatelessWidget {
  const _FlatArt(this.bg, this.fg, {required this.size, required this.radius});
  final Color bg, fg;
  final double size, radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: SizedBox(
      width: size,
      height: size,
      child: ColoredBox(
        color: bg,
        child: Stack(
          children: [
            Positioned(
              right: -size * 0.15,
              bottom: -size * 0.15,
              child: Container(
                width: size * 0.7,
                height: size * 0.7,
                decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
              ),
            ),
            Positioned(
              left: size * 0.14,
              top: size * 0.14,
              child: Container(
                width: size * 0.12,
                height: size * 0.12,
                decoration: BoxDecoration(
                  color: fg.withValues(alpha: 0.6),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
