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
  late final Future<List<Album>> _random = app.api!.albums(
    'random',
    size: 4,
    kept: true,
  );

  Future<List<Album>> _recentAlbums() async {
    final recent = await app.api!.albums('recent', size: 5, kept: true);
    return recent.isEmpty
        ? app.api!.albums('newest', size: 5, kept: true)
        : recent;
  }

  @override
  void reload() => _recent = _recentAlbums();

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final user = app.api!.user.trim();
    // Not a ListView: it drops a section scrolled out of view, and the section
    // comes back as a spinner of another height for a frame, which jumps.
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 12, 0),
            child: Row(
              children: [
                Tap(
                  onTap: () => showProfilesSheet(context),
                  label: 'Switch profile',
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: Container(
                        width: 34,
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: t.ac,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          user.isEmpty ? '?' : user[0].toUpperCase(),
                          style: ts(15, 700, color: t.onAc),
                        ),
                      ),
                    ),
                  ),
                ),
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
          const SizedBox(height: 28),
          _discovery(t),
          const SizedBox(height: 28),
          _madeForYou(t),
          const SizedBox(height: 28),
          _newToYou(t),
          const SizedBox(height: 28),
          _rediscover(t),
        ],
      ),
    );
  }

  // UNWIRED: approximation of the canvas' mixed tile set (liked songs, mixes,
  // albums, smart playlist). Real data: Liked songs plus recently played albums.
  Widget _quick(UT t) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Loader<List<Album>>(
      future: _recent,
      builder: (context, albums) {
        final tiles = <Widget>[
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
        ];
        return GridView.count(
          crossAxisCount: 2,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          mainAxisExtent: 56,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: tiles,
        );
      },
    ),
  );

  Widget _discovery(UT t) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final level = (int.tryParse(app.str('discovery', '2')) ?? 2).clamp(0, 4);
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
                Text(discoveryLabels[level], style: ts(13, 600, color: t.acTx)),
              ],
            ),
            const SizedBox(height: 8),
            // UNWIRED: the level is persisted but nothing reads it.
            Row(
              children: [
                for (var i = 0; i < 5; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: Tap(
                      label: discoveryLabels[i],
                      onTap: () => app.setStr('discovery', '$i'),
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
                  Text('${discoveryPcts[level]} new to you'),
                  const Text('New'),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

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

  // UNWIRED: mixes are fake; see `mixes` in unwired.dart.
  Widget _madeForYou(UT t) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _header(t, 'Made for you', 'Mixes and radios'),
      const SizedBox(height: 12),
      _hList([
        for (final m in mixes)
          Tap(
            onTap: () => push(context, PlaylistScreen.mix(m)),
            child: SizedBox(
              width: 148,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 148,
                    height: 148,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: m.bg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          m.eyebrow.toUpperCase(),
                          style: ts(11, 700, color: m.ink, spacing: 1.2),
                        ),
                        if (m.n != null)
                          Text(
                            m.n!,
                            style: ts(
                              56,
                              800,
                              color: m.ink,
                              display: true,
                              height: 0.9,
                            ),
                          )
                        else
                          Icon(m.icon, size: 44, color: m.ink),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(m.name, style: ts(14, 700, color: t.tx)),
                  const SizedBox(height: 6),
                  Text(m.who, style: ts(12, 400, color: t.tx2, height: 1.35)),
                ],
              ),
            ),
          ),
      ]),
    ],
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

  // UNWIRED: random albums stand in for "least recently played"; Subsonic has
  // no such query.
  Widget _rediscover(UT t) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Rediscover', style: hSection(t)),
        const SizedBox(height: 12),
        Loader<List<Album>>(
          future: _random,
          builder: (context, albums) => Column(
            children: [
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
                          sub: a.played == null
                              ? a.artist
                              : '${a.artist} · Last played ${_ago(a.played!)}',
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
      ],
    ),
  );
}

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
