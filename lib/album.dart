import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'add_music.dart';
import 'app.dart';
import 'offline.dart';
import 'sheets.dart';
import 'subsonic.dart';
import 'theme.dart';
import 'widgets.dart';

/// Back button on top of album, artist and playlist headers, with an optional
/// [action] or "more" button across from it.
class DetailBar extends StatelessWidget {
  const DetailBar({super.key, required this.color, this.action, this.onMore});
  final Color color;
  final Widget? action;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconTap(
          Icons.arrow_back_rounded,
          label: 'Back',
          color: color,
          onTap: () => Navigator.of(context).pop(),
        ),
        ?action,
        if (onMore != null)
          IconTap(
            Icons.more_horiz_rounded,
            label: 'More options',
            color: color,
            onTap: onMore,
          ),
      ],
    ),
  );
}

class ActionCircle extends StatelessWidget {
  const ActionCircle({super.key, required this.playing, required this.onTap});
  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Tap(
      onTap: onTap,
      label: playing ? 'Pause' : 'Play',
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(color: t.ac, shape: BoxShape.circle),
        child: Icon(
          playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
          size: 28,
          color: t.onAc,
        ),
      ),
    );
  }
}

/// The canvas' download toggle of an album or playlist header.
class DownloadTap extends StatelessWidget {
  const DownloadTap(this.pack, {super.key, required this.color});
  final Pack pack;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final on = app.isDownloaded(pack.key);
    final what = pack.kind.toLowerCase();
    return IconTap(
      on ? Icons.download_for_offline_rounded : Icons.arrow_circle_down_rounded,
      label: on ? 'Remove download' : 'Download $what',
      color: on ? UT.of(context).acTx : color,
      onTap: () => app.toggleDownload(pack),
    );
  }
}

class AlbumScreen extends StatefulWidget {
  const AlbumScreen(this.id, {super.key});
  final String id;

  @override
  State<AlbumScreen> createState() => _AlbumScreenState();
}

class _AlbumScreenState extends State<AlbumScreen> {
  late final Future<Album> _album = _load();

  /// From the server, or from its download when the server is out of reach.
  Future<Album> _load() async {
    try {
      return await app.api!.album(widget.id);
    } on SubsonicError {
      final kept = app.pack('album:${widget.id}');
      if (kept == null) rethrow;
      return Album.fromJson(kept.data);
    }
  }

  @override
  Widget build(BuildContext context) =>
      Loader<Album>(future: _album, builder: (_, album) => _AlbumBody(album));
}

class _AlbumBody extends StatefulWidget {
  const _AlbumBody(this.album);
  final Album album;

  @override
  State<_AlbumBody> createState() => _AlbumBodyState();
}

class _AlbumBodyState extends State<_AlbumBody> {
  Color? _art;
  Future<Artist>? _artist;
  Future<List<Album>>? _similar;

  Album get album => widget.album;

  @override
  void initState() {
    super.initState();
    final id = album.artistId;
    if (id != null) _artist = app.api!.artist(id);
    final art = album.coverArt;
    if (art != null && app.dynamicColor) {
      ColorScheme.fromImageProvider(provider: app.cover(art, 96))
          .then((s) {
            if (mounted) setState(() => _art = s.primary);
          })
          .catchError((Object _) {});
    }
  }

  bool get _active => app.live == null && app.from == album.name;

  Future<void> _play({int index = 0}) =>
      app.play(album.songs, index: index, from: album.name);

  void _playOrPause() => _active ? app.toggle() : _play();

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final tint = Tint.of(t, _art);
    final format = album.songs.firstOrNull?.format ?? '';
    final artistId = album.artistId;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 500),
            color: tint.bg,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DetailBar(
                  color: tint.ink,
                  onMore: () => showMoreSheet(context, album: album),
                ),
                const SizedBox(height: 14),
                Center(
                  child: Container(
                    width: 232,
                    height: 232,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x59000000),
                          blurRadius: 40,
                          offset: Offset(0, 16),
                        ),
                      ],
                    ),
                    child: Cover(album.coverArt, size: 232, radius: 6),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  album.name,
                  style: ts(
                    26,
                    800,
                    display: true,
                    height: 1.1,
                    color: tint.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Tap(
                  onTap: artistId == null
                      ? null
                      : () => push(context, ArtistScreen(artistId)),
                  child: Text(
                    album.artist,
                    style: ts(15, 600, color: tint.ink),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Text(
                      [
                        'Album',
                        if (album.year != null) '${album.year}',
                        tracksMeta(album.songs.length, album.duration),
                      ].join(' · '),
                      style: ts(13, 400, color: tint.ink2),
                    ),
                    if (format.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: tint.ink2),
                        ),
                        child: Text(
                          format,
                          style: ts(11, 700, color: tint.ink, spacing: 0.3),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Transform.translate(
                      offset: const Offset(-10, 0),
                      child: Row(
                        children: [
                          IconTap(
                            album.starred
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            label: 'Like album',
                            color: tint.ink,
                            onTap: () => app.toggleStarAlbum(album),
                          ),
                          DownloadTap(Pack.album(album), color: tint.ink),
                        ],
                      ),
                    ),
                    const Spacer(),
                    IconTap(
                      Icons.shuffle_rounded,
                      label: 'Shuffle',
                      size: 22,
                      color: app.shuffle ? t.acTx : tint.ink,
                      onTap: app.toggleShuffle,
                    ),
                    ActionCircle(
                      playing: _active && app.playing,
                      onTap: _playOrPause,
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              children: [
                for (var i = 0; i < album.songs.length; i++)
                  SongRow(
                    album.songs[i],
                    number: album.songs[i].track ?? i + 1,
                    onTap: () => _play(index: i),
                    onMore: () => showMoreSheet(context, song: album.songs[i]),
                  ),
              ],
            ),
          ),
          if (app.has('similarAlbums'))
            _fansAlsoPlay(context, t)
          else
            _moreBy(context, t),
        ],
      ),
    );
  }

  /// Falls back to [_moreBy] when the engine has no similar albums.
  Widget _fansAlsoPlay(BuildContext context, UT t) =>
      FutureBuilder<List<Album>>(
        future: _similar ??= app.api!.similarAlbums(album.id),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SizedBox.shrink();
          }
          final similar = snap.data ?? const <Album>[];
          if (snap.hasError || similar.isEmpty) return _moreBy(context, t);
          return _albumRow(
            context,
            t,
            'Fans also play',
            similar,
            byArtist: true,
          );
        },
      );

  Widget _moreBy(BuildContext context, UT t) => FutureBuilder<Artist>(
    future: _artist,
    builder: (context, snap) =>
        _albumRow(context, t, 'More by ${album.artist}', [
          for (final a in snap.data?.albums ?? const <Album>[])
            if (a.id != album.id) a,
        ]),
  );

  Widget _albumRow(
    BuildContext context,
    UT t,
    String title,
    List<Album> albums, {
    bool byArtist = false,
  }) {
    if (albums.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(title, style: hSection(t)),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 178,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: albums.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => _AlbumTile(
                albums[i],
                width: 120,
                byArtist: byArtist,
                onTap: () => push(context, AlbumScreen(albums[i].id)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AlbumTile extends StatelessWidget {
  const _AlbumTile(
    this.album, {
    this.width,
    this.byArtist = false,
    required this.onTap,
  });
  final Album album;
  final double? width;
  final VoidCallback onTap;

  /// Names the artist under the title instead of the year.
  final bool byArtist;

  @override
  Widget build(BuildContext context) {
    final cover = width == null
        ? AspectRatio(aspectRatio: 1, child: Cover(album.coverArt, radius: 6))
        : Cover(album.coverArt, size: width, radius: 6);
    return Tap(
      onTap: onTap,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            cover,
            const SizedBox(height: 6),
            TwoLine(
              album.name,
              byArtist ? album.artist : album.year?.toString() ?? album.artist,
              size: 13,
              gap: 0,
            ),
          ],
        ),
      ),
    );
  }
}

class ArtistScreen extends StatefulWidget implements EdgeToEdge {
  const ArtistScreen(this.id, {super.key});
  final String id;

  @override
  State<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends State<ArtistScreen> {
  late final Future<Artist> _artist = app.api!.artist(widget.id);
  late final Future<List<Song>> _top = _artist.then(
    (artist) => app.api!.topSongs(artist.name),
  );

  @override
  Widget build(BuildContext context) => Loader<Artist>(
    future: _artist,
    failed: (_, message) => SafeArea(bottom: false, child: message),
    builder: (context, artist) => _ArtistBody(artist, _top),
  );
}

class _ArtistBody extends StatefulWidget {
  const _ArtistBody(this.artist, this.top);
  final Artist artist;
  final Future<List<Song>> top;

  @override
  State<_ArtistBody> createState() => _ArtistBodyState();
}

class _ArtistBodyState extends State<_ArtistBody> {
  Artist get artist => widget.artist;

  /// The artist's photo; null without one, or when it cannot be shown.
  late ImageProvider? _photo = switch (artist.coverArt) {
    // Wider than any [Cover]: it spans the page.
    final art? => app.cover(art, 1200),
    null => null,
  };

  /// The page falls back to its plain header.
  void _noPhoto() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) setState(() => _photo = null);
  });

  /// Nothing while the server has not answered, or when it has no top songs.
  Widget _topSongs(UT t) => FutureBuilder<List<Song>>(
    future: widget.top,
    builder: (context, snap) {
      final songs = snap.data ?? const <Song>[];
      if (songs.isEmpty) return const SizedBox.shrink();
      return ListenableBuilder(
        listenable: app,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Top songs', style: hSection(t)),
            const SizedBox(height: 4),
            for (final (i, song) in songs.indexed)
              SongRow(
                song,
                sub: song.album,
                onTap: () => app.play(songs, index: i, from: artist.name),
                onMore: () => showMoreSheet(context, song: song),
              ),
            const SizedBox(height: 20),
          ],
        ),
      );
    },
  );

  VoidCallback? get _onAdd => !app.addsMusic || artist.outsideId == null
      ? null
      : () => showAddMoreSheet(context, artist);

  Future<void> _radio() async {
    try {
      await app.startRadio(artist.id, artist.name);
    } on SubsonicError catch (e) {
      toast(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final count = artist.albums.length;
    final albums = '$count ${count == 1 ? 'album' : 'albums'}';
    final photo = _photo;
    final onAdd = _onAdd;
    final page = CustomScrollView(
      slivers: [
        if (photo != null)
          // The page can be narrower than the window.
          SliverLayoutBuilder(
            builder: (context, box) => SliverPersistentHeader(
              pinned: true,
              delegate: _PhotoHeader(
                t: t,
                photo: photo,
                name: artist.name,
                sub: albums,
                width: box.crossAxisExtent,
                top: MediaQuery.paddingOf(context).top,
                onAdd: onAdd,
                onError: _noPhoto,
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (photo == null) ...[
                  DetailBar(
                    color: t.tx,
                    action: onAdd == null
                        ? null
                        : _AddTap(
                            artist.name,
                            color: t.tx,
                            fill: t.s2,
                            onTap: onAdd,
                          ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    artist.name,
                    style: ts(26, 800, display: true, height: 1.1, color: t.tx),
                  ),
                  const SizedBox(height: 6),
                  Text(albums, style: ts(13, 400, color: t.tx2)),
                ],
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    // A pill fills the width it is given, and Wrap gives the
                    // whole line.
                    for (final pill in [
                      if (count > 0) ...[
                        PillButton(
                          'Play',
                          icon: Icons.play_arrow_rounded,
                          onTap: () => app.playArtist(artist),
                        ),
                        PillButton(
                          'Shuffle',
                          icon: Icons.shuffle_rounded,
                          filled: false,
                          onTap: () => app.shuffleArtist(artist),
                        ),
                      ],
                      PillButton(
                        'Radio',
                        icon: Icons.sensors_rounded,
                        filled: false,
                        onTap: _radio,
                      ),
                    ])
                      IntrinsicWidth(child: pill),
                  ],
                ),
                const SizedBox(height: 20),
                _topSongs(t),
                Text('Albums', style: hSection(t)),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 16,
              crossAxisSpacing: 12,
              childAspectRatio: 0.76,
            ),
            itemCount: count,
            itemBuilder: (context, i) => _AlbumTile(
              artist.albums[i],
              onTap: () => push(context, AlbumScreen(artist.albums[i].id)),
            ),
          ),
        ),
      ],
    );
    return photo == null ? SafeArea(bottom: false, child: page) : page;
  }
}

/// The button that asks Streamline for the rest of an artist. Its text folds
/// away as [open] goes to 0, to leave the icon alone.
class _AddTap extends StatelessWidget {
  const _AddTap(
    this.name, {
    required this.color,
    required this.fill,
    required this.onTap,
    this.open = 1,
  });
  final String name;
  final Color color, fill;
  final double open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    label: 'Add $name to Streamline',
    child: ExcludeSemantics(
      child: Container(
        height: 44,
        decoration: ShapeDecoration(color: fill, shape: const StadiumBorder()),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 44, child: Icon(Icons.add_rounded, color: color)),
            if (open > 0)
              ClipRect(
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: open,
                  child: Opacity(
                    opacity: open,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.5,
                        child: Text(
                          'Add to Streamline',
                          maxLines: 1,
                          style: ts(14, 700, color: color),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// The artist's photo under the status bar with the name on it. Scrolling
/// folds it into a bar that keeps the buttons and the name.
class _PhotoHeader extends SliverPersistentHeaderDelegate {
  const _PhotoHeader({
    required this.t,
    required this.photo,
    required this.name,
    required this.sub,
    required this.width,
    required this.top,
    required this.onAdd,
    required this.onError,
  });
  final UT t;
  final ImageProvider photo;
  final String name, sub;

  /// The page's width and the height of the status bar over it.
  final double width, top;
  final VoidCallback? onAdd;
  final VoidCallback onError;

  static const _bar = 48.0;

  @override
  double get minExtent => top + _bar;

  @override
  double get maxExtent => max(width * .75, minExtent + 160);

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) {
    final folded = (shrink / (maxExtent - minExtent)).clamp(0.0, 1.0);
    // The name on the photo is gone before the bar's comes in.
    final onPhoto = (1 - folded * 2).clamp(0.0, 1.0);
    final inBar = ((folded - .75) * 4).clamp(0.0, 1.0);
    final icon = Color.lerp(Colors.white, t.tx, inBar)!;
    final fill = Color.fromRGBO(0, 0, 0, .45 * (1 - inBar));
    return AnnotatedRegion(
      value: statusBar(onDark: t.dark || inBar < .5),
      child: ColoredBox(
        color: t.bg,
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                // Slower than the page, so the photo sinks behind it.
                top: -shrink * .5,
                left: 0,
                right: 0,
                height: maxExtent,
                child: Opacity(
                  opacity: 1 - inBar,
                  child: Image(
                    image: photo,
                    fit: BoxFit.cover,
                    // Faces are in the upper half of most photos.
                    alignment: const Alignment(0, -.5),
                    gaplessPlayback: true,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) {
                      onError();
                      return const SizedBox();
                    },
                    frameBuilder: (_, child, frame, sync) => sync
                        ? child
                        : AnimatedOpacity(
                            opacity: frame == null ? 0 : 1,
                            duration: const Duration(milliseconds: 250),
                            child: child,
                          ),
                  ),
                ),
              ),
              // Dark under the status bar, the page's colour under the name.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: top + _bar,
                child: Opacity(
                  opacity: 1 - inBar,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x80000000), Color(0x00000000)],
                      ),
                    ),
                  ),
                ),
              ),
              // Past the edge and solid before it: at a height that is not a
              // whole pixel, the photo would show there as a line.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                bottom: -1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [.35, .75, .97],
                      colors: [
                        t.bg.withValues(alpha: 0),
                        t.bg.withValues(alpha: .7),
                        t.bg,
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 0,
                child: Opacity(
                  opacity: onPhoto,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: ts(
                          40,
                          800,
                          display: true,
                          height: 1.05,
                          color: t.tx,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(sub, style: ts(13, 400, color: t.tx2)),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: top,
                left: 16,
                right: 16,
                height: _bar,
                child: Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: fill,
                        shape: BoxShape.circle,
                      ),
                      child: IconTap(
                        Icons.arrow_back_rounded,
                        label: 'Back',
                        color: icon,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ExcludeSemantics(
                        excluding: inBar == 0,
                        child: Opacity(
                          opacity: inBar,
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: hSection(t),
                          ),
                        ),
                      ),
                    ),
                    if (onAdd case final onAdd?) ...[
                      const SizedBox(width: 8),
                      _AddTap(
                        name,
                        color: icon,
                        fill: fill,
                        open: onPhoto,
                        onTap: onAdd,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_PhotoHeader old) =>
      t != old.t ||
      photo != old.photo ||
      name != old.name ||
      sub != old.sub ||
      width != old.width ||
      top != old.top ||
      (onAdd == null) != (old.onAdd == null);
}
