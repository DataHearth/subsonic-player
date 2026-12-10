import 'package:material_ui/material_ui.dart';

import 'album.dart';
import 'app.dart';
import 'offline.dart';
import 'sheets.dart';
import 'subsonic.dart';
import 'theme.dart';
import 'unwired.dart';
import 'widgets.dart';

class _Data {
  const _Data(this.desc, this.meta, this.pack);
  final String desc, meta;

  /// The songs, as they are downloaded and handed to the options sheet.
  final Pack pack;
  String get title => pack.title;
  List<Song> get songs => pack.songs;
}

class PlaylistScreen extends StatefulWidget {
  /// A playlist stored on the server.
  const PlaylistScreen.server(String this.id, {super.key})
    : liked = false,
      mix = null,
      serverMix = null;

  /// The starred songs ("Liked songs").
  const PlaylistScreen.liked({super.key})
    : id = null,
      liked = true,
      mix = null,
      serverMix = null;

  /// A tuned radio from `unwired.dart`.
  const PlaylistScreen.mix(Mix this.mix, {super.key})
    : id = null,
      liked = false,
      serverMix = null;

  /// One of the engine's mixes.
  const PlaylistScreen.serverMix(ServerMix this.serverMix, {super.key})
    : id = null,
      liked = false,
      mix = null;

  final String? id;
  final bool liked;
  final Mix? mix;
  final ServerMix? serverMix;

  MixLook? get _look => switch (serverMix) {
    final m? => MixLook.of(m),
    _ => mix?.look,
  };

  @override
  State<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends State<PlaylistScreen> with Refresh {
  late Future<_Data> _data = _load();

  /// A daily mix opens on its kept songs, which can be yesterday's.
  @override
  void reload() {
    if (widget.serverMix != null) _data = _load()..ignore();
  }

  Future<_Data> _load() async {
    final api = app.api!;
    final daily = widget.serverMix;
    if (daily != null) {
      final (m, songs) = await api.mix(daily.id);
      final seconds = songs.fold(0, (sum, s) => sum + s.duration);
      return _Data(
        m.subtitle,
        'Made for you · ${tracksMeta(songs.length, seconds, noun: 'song')}',
        Pack.list('mix:${m.id}', m.name, songs),
      );
    }
    final mix = widget.mix;
    if (mix != null) {
      // UNWIRED: a tuned radio has no songs until the engine provides them;
      // it opens only behind `app.has('radios')`.
      return _Data(
        mix.who,
        'Endless radio',
        Pack.list('mix:${mix.id}', mix.name, const []),
      );
    }
    // From the server, or from the download when it is out of reach.
    if (widget.liked) {
      Pack liked;
      try {
        liked = Pack.list('liked', 'Liked songs', (await api.starred()).songs);
      } on SubsonicError {
        final kept = app.pack('liked');
        if (kept == null) rethrow;
        liked = kept;
      }
      final n = liked.songs.length;
      return _Data(
        'Everything you’ve hearted.',
        '$n ${n == 1 ? 'song' : 'songs'}',
        liked,
      );
    }
    Playlist p;
    try {
      p = await api.playlist(widget.id!);
    } on SubsonicError {
      final kept = app.pack('playlist:${widget.id}');
      if (kept == null) rethrow;
      p = Playlist.fromJson(kept.data);
    }
    return _Data(
      p.comment ?? '',
      tracksMeta(p.songs.length, p.duration),
      Pack.playlist(p),
    );
  }

  @override
  Widget build(BuildContext context) => Loader<_Data>(
    future: _data,
    builder: (_, data) => Pull(
      child: _Body(
        data,
        look: widget._look,
        radio: widget.mix != null,
        liked: widget.liked,
      ),
    ),
  );
}

class _Body extends StatelessWidget {
  const _Body(
    this.data, {
    required this.look,
    required this.radio,
    required this.liked,
  });
  final _Data data;
  final MixLook? look;
  final bool radio, liked;

  bool get _active => app.live == null && app.from == data.title;

  Future<void> _play({int index = 0}) => app.play(
    data.songs,
    index: index,
    from: data.title,
    source: data.pack.key,
  );

  Widget _tile(UT t) {
    final m = look;
    if (m != null) {
      return Container(
        color: m.bg,
        child: MixBackdrop(
          m,
          unit: 14,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  m.eyebrow.toUpperCase(),
                  style: ts(13, 700, color: m.ink, spacing: 1.4),
                ),
                if (m.n != null)
                  Text(
                    m.n!,
                    style: ts(
                      96,
                      800,
                      display: true,
                      height: 0.85,
                      color: m.ink,
                    ),
                  )
                else if (m.icon != null)
                  Icon(m.icon, size: 72, color: m.ink),
              ],
            ),
          ),
        ),
      );
    }
    if (liked) {
      return ColoredBox(
        color: t.ac,
        child: Center(
          child: Icon(Icons.favorite_rounded, size: 88, color: t.onAc),
        ),
      );
    }
    return Cover(data.pack.coverArt, size: 220, radius: 8);
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final tint = Tint.of(t, app.dynamicColor ? look?.bg : null);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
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
                  onMore: () => showMoreSheet(context, playlist: data.pack),
                ),
                const SizedBox(height: 14),
                Center(
                  child: Container(
                    width: 220,
                    height: 220,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x59000000),
                          blurRadius: 40,
                          offset: Offset(0, 16),
                        ),
                      ],
                    ),
                    child: _tile(t),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  data.title,
                  style: ts(
                    26,
                    800,
                    display: true,
                    height: 1.1,
                    color: tint.ink,
                  ),
                ),
                if (data.desc.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    data.desc,
                    style: ts(14, 400, height: 1.45, color: tint.ink2),
                  ),
                ],
                const SizedBox(height: 6),
                Text(data.meta, style: ts(13, 400, color: tint.ink2)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (!radio)
                      Transform.translate(
                        offset: const Offset(-10, 0),
                        child: DownloadTap(data.pack, color: tint.ink),
                      ),
                    const Spacer(),
                    if (!radio)
                      IconTap(
                        Icons.shuffle_rounded,
                        label: 'Shuffle',
                        size: 22,
                        color: app.shuffle ? t.acTx : tint.ink,
                        onTap: app.toggleShuffle,
                      ),
                    if (data.songs.isNotEmpty)
                      ActionCircle(
                        playing: _active && app.playing,
                        onTap: _active ? app.toggle : _play,
                      ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: data.songs.isEmpty
                ? Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    padding: const EdgeInsets.all(20),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: t.s1,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      liked
                          ? 'Nothing liked yet. Heart a song to find it here.'
                          : 'Empty for now. Add songs from the ⋯ menu on any song or album.',
                      textAlign: TextAlign.center,
                      style: ts(14, 400, height: 1.45, color: t.tx2),
                    ),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < data.songs.length; i++)
                        SongRow(data.songs[i], onTap: () => _play(index: i)),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
