import 'dart:async';

import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'queue.dart';
import 'sheets.dart';
import 'subsonic.dart';
import 'theme.dart';
import 'widgets.dart';

class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  bool _lyricsOn = false;
  Future<List<LyricLine>>? _lyrics;
  String? _lyricsFor;

  Future<List<LyricLine>> _lyricsOf(Song song) {
    if (_lyricsFor != song.id) {
      _lyricsFor = song.id;
      _lyrics = app.api!
          .lyrics(song.id)
          .catchError((Object _) => <LyricLine>[]);
    }
    return _lyrics!;
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final tint = app.tint(t);
        final accent = app.dynamicColor ? tint.ink : t.acTx;
        final station = app.live;
        // The queue stays behind a live station: its track is not playing.
        final song = station != null ? null : app.current;
        return Scaffold(
          backgroundColor: t.bg,
          body: AnimatedContainer(
            duration: const Duration(milliseconds: 500),
            color: tint.bg,
            child: SafeArea(
              child: station == null && song == null
                  ? const SizedBox.shrink()
                  : LayoutBuilder(
                      builder: (context, box) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: box.maxHeight),
                          child: IntrinsicHeight(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                              child: _body(
                                context,
                                t,
                                tint,
                                accent,
                                song,
                                station,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _body(
    BuildContext context,
    UT t,
    Tint tint,
    Color accent,
    Song? song,
    Station? station,
  ) {
    final width = MediaQuery.sizeOf(context).width - 48;
    // The canvas draws 342 on its 390-wide frame, i.e. the full content
    // width; 432 is that same width at the 480 column cap in main.dart.
    final coverSize = width < 432 ? width : 432.0;
    final next = app.upNext.firstOrNull;
    final onAir = station == null ? null : app.onAir;
    final title = onAir?.title ?? station?.name ?? song!.title;
    final subtitle = station != null
        ? onAir?.artist ?? 'Live radio'
        : song!.artist;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Transform.translate(
          offset: const Offset(-10, 0),
          child: SizedBox(
            height: 48,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconTap(
                  Icons.keyboard_arrow_down_rounded,
                  size: 30,
                  color: tint.ink,
                  label: 'Close player',
                  onTap: () => Navigator.of(context).pop(),
                ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      onAir != null
                          ? 'LIVE RADIO'
                          : station != null
                          ? 'LISTENING TO'
                          : 'PLAYING FROM',
                      style: ts(11, 600, color: tint.ink2, spacing: 1),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      onAir != null
                          ? station!.name
                          : station != null
                          ? 'Internet radio'
                          : app.from,
                      style: ts(13, 700, color: tint.ink),
                    ),
                  ],
                ),
                IconTap(
                  Icons.more_horiz_rounded,
                  size: 24,
                  color: tint.ink,
                  label: 'More options',
                  onTap: song == null
                      ? null
                      : () => showMoreSheet(context, song: song),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: coverSize,
          child: _lyricsOn && song != null
              ? Center(
                  child: SizedBox(
                    width: coverSize,
                    height: coverSize,
                    child: _lyricsPanel(tint, song),
                  ),
                )
              : GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragEnd: skipOnSwipe,
                  child: Center(
                    child: AnimatedScale(
                      scale: app.playing ? 1 : 0.86,
                      duration: const Duration(milliseconds: 500),
                      curve: easeOut,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x59000000),
                              blurRadius: 50,
                              offset: Offset(0, 20),
                            ),
                          ],
                        ),
                        child: SizedBox(
                          width: coverSize,
                          height: coverSize,
                          child: Cover(
                            song?.coverArt,
                            radius: 8,
                            size: coverSize,
                            icon: Icons.radio_rounded,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(
                      24,
                      800,
                      display: true,
                      height: 1.15,
                      color: tint.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(15, 400, color: tint.ink2),
                  ),
                ],
              ),
            ),
            if (song != null)
              Transform.translate(
                offset: const Offset(10, 0),
                child: IconTap(
                  song.starred
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 26,
                  color: song.starred ? accent : tint.ink,
                  label: song.starred
                      ? 'Remove from liked songs'
                      : 'Add to liked songs',
                  onTap: () => app.toggleStar(song),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _chips(t, tint, song),
        const SizedBox(height: 18),
        if (song != null)
          _SeekBar(song: song, tint: tint)
        else
          _LiveBar(tint: tint),
        const SizedBox(height: 8),
        _transport(t, tint),
        if (next != null) ...[
          const SizedBox(height: 14),
          _nextStrip(tint, next),
        ],
        const Spacer(),
        const SizedBox(height: 8),
        _bottomRow(context, tint, accent),
      ],
    );
  }

  Widget _lyricsPanel(Tint tint, Song song) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: tint.chip,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Loader<List<LyricLine>>(
      future: _lyricsOf(song),
      builder: (context, lines) {
        if (lines.isEmpty) {
          return Center(
            child: Text(
              'No lyrics for this track',
              style: ts(15, 600, color: tint.ink2),
            ),
          );
        }
        final synced = lines.first.start != null;
        return Column(
          children: [
            Expanded(
              child: synced
                  ? _SyncedLyrics(lines: lines, tint: tint)
                  : SingleChildScrollView(
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: Text(
                          lines.map((l) => l.text).join('\n'),
                          style: ts(
                            18,
                            600,
                            display: true,
                            height: 1.5,
                            color: tint.ink,
                          ),
                        ),
                      ),
                    ),
            ),
            if (synced) ...[
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'SYNCED LYRICS',
                  style: ts(11, 600, color: tint.ink2, spacing: 0.6),
                ),
              ),
            ],
          ],
        );
      },
    ),
  );

  Widget _chips(UT t, Tint tint, Song? song) {
    Widget chip(String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: tint.chip,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: ts(11, 600, color: tint.ink)),
    );

    if (song == null) {
      return Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFD92D20),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'LIVE',
                  style: ts(11, 800, color: Colors.white, spacing: 0.6),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            border: Border.all(color: tint.ink2),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            song.format,
            style: ts(11, 700, color: tint.ink, spacing: 0.3),
          ),
        ),
        if ((song.bpm ?? 0) > 0) ...[
          const SizedBox(width: 6),
          chip('${song.bpm} BPM'),
        ],
        const Spacer(),
        if (app.has('continuation') && song.reason != null)
          Tap(
            onTap: () => showWhySheet(context),
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: tint.chip,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, size: 13, color: tint.ink),
                  const SizedBox(width: 5),
                  Text('Why this?', style: ts(12, 700, color: tint.ink)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _transport(UT t, Tint tint) {
    final repeat = app.repeat;
    Widget dot(Widget child, bool on) => Opacity(
      opacity: on ? 1 : 0.6,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (on)
              Positioned(
                bottom: 4,
                child: Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tint.ink,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            child,
          ],
        ),
      ),
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Tap(
          label: 'Shuffle',
          onTap: app.live != null ? null : app.toggleShuffle,
          child: dot(
            Icon(Icons.shuffle_rounded, size: 24, color: tint.ink),
            app.shuffle,
          ),
        ),
        IconTap(
          Icons.skip_previous_rounded,
          size: 34,
          box: 56,
          color: tint.ink,
          label: 'Previous',
          onTap: app.prev,
        ),
        Tap(
          label: app.playing ? 'Pause' : 'Play',
          onTap: app.toggle,
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: tint.ink, shape: BoxShape.circle),
            child: Icon(
              app.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 34,
              color: tint.bg,
            ),
          ),
        ),
        IconTap(
          Icons.skip_next_rounded,
          size: 34,
          box: 56,
          color: tint.ink,
          label: 'Next',
          onTap: app.next,
        ),
        Tap(
          label: switch (repeat) {
            LoopMode.off => 'Repeat off',
            LoopMode.all => 'Repeat all',
            LoopMode.one => 'Repeat one',
          },
          onTap: app.live != null ? null : app.cycleRepeat,
          child: dot(
            Icon(
              repeat == LoopMode.one
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              size: 24,
              color: tint.ink,
            ),
            repeat != LoopMode.off,
          ),
        ),
      ],
    );
  }

  Widget _nextStrip(Tint tint, Song next) {
    final why = app.has('continuation');
    final reason = why ? next.reason : null;
    return Tap(
      label: 'Up next: ${next.title} by ${next.artist}. Open queue',
      onTap: () => pushRoot(context, const QueueScreen()),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
        decoration: BoxDecoration(
          color: tint.chip,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Cover(next.coverArt, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'UP NEXT',
                    style: ts(11, 700, color: tint.ink2, spacing: 0.8),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${next.title} · ${next.artist}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(14, 600, color: tint.ink),
                        ),
                      ),
                      if (why && next.isNew) ...[
                        const SizedBox(width: 6),
                        const NewBadge(),
                      ],
                    ],
                  ),
                  if (reason != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      reason,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ts(12, 400, color: tint.ink2),
                    ),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: tint.ink2),
          ],
        ),
      ),
    );
  }

  Widget _bottomRow(BuildContext context, Tint tint, Color accent) {
    final live = app.live != null;
    return Transform.translate(
      offset: const Offset(-10, 0),
      child: SizedBox(
        width: MediaQuery.sizeOf(context).width - 28,
        child: Row(
          children: [
            if (app.has('devices'))
              Expanded(
                child: Tap(
                  label: 'Play on another device',
                  onTap: () => showDevicesSheet(context),
                  child: SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        const SizedBox(width: 10),
                        Icon(
                          Icons.phone_android_rounded,
                          size: 20,
                          color: tint.ink,
                        ),
                        const SizedBox(width: 8),
                        // UNWIRED: playback only ever happens on this device.
                        Text('This phone', style: ts(13, 600, color: tint.ink)),
                      ],
                    ),
                  ),
                ),
              )
            else
              const Spacer(),
            if (!live)
              IconTap(
                Icons.lyrics_outlined,
                size: 22,
                color: _lyricsOn ? accent : tint.ink,
                label: 'Lyrics',
                onTap: () => setState(() => _lyricsOn = !_lyricsOn),
              ),
            if (!live)
              IconTap(
                Icons.queue_music_rounded,
                size: 22,
                color: tint.ink,
                label: 'Queue',
                onTap: () => pushRoot(context, const QueueScreen()),
              ),
            IconTap(
              Icons.bedtime_outlined,
              size: 22,
              color: app.sleepLabel != 'Off' ? accent : tint.ink,
              label: 'Sleep timer',
              onTap: () => showSleepSheet(context),
            ),
            IconTap(
              Icons.tune_rounded,
              size: 22,
              color: tint.ink,
              label: 'Equalizer',
              onTap: () => showEqSheet(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeekBar extends StatefulWidget {
  const _SeekBar({required this.song, required this.tint});
  final Song song;
  final Tint tint;

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final tint = widget.tint;
    return StreamBuilder<Duration>(
      stream: app.player.positionStream,
      builder: (context, snap) {
        final total =
            app.player.duration ?? Duration(seconds: widget.song.duration);
        final ms = total.inMilliseconds;
        final pos = snap.data ?? app.player.position;
        final frac = _drag ?? (ms == 0 ? 0.0 : pos.inMilliseconds / ms);
        final shown = _drag != null
            ? Duration(milliseconds: (_drag! * ms).round())
            : pos;
        final dragging = _drag != null;
        final trackH = dragging ? 6.0 : 4.0;
        final thumb = dragging ? 18.0 : 12.0;

        return Column(
          children: [
            // Not a LayoutBuilder: the screen sizes itself with an
            // IntrinsicHeight, which a LayoutBuilder descendant makes throw.
            Builder(
              builder: (context) {
                double at(Offset p) =>
                    (p.dx / context.size!.width).clamp(0.0, 1.0);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (d) =>
                      setState(() => _drag = at(d.localPosition)),
                  onHorizontalDragUpdate: (d) =>
                      setState(() => _drag = at(d.localPosition)),
                  onHorizontalDragEnd: (_) => _commit(ms),
                  onHorizontalDragCancel: () => setState(() => _drag = null),
                  onTapUp: (d) {
                    _drag = at(d.localPosition);
                    _commit(ms);
                  },
                  child: SizedBox(
                    height: 28,
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          height: trackH,
                          decoration: BoxDecoration(
                            color: tint.track,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        FractionallySizedBox(
                          widthFactor: frac.clamp(0.0, 1.0),
                          child: Container(
                            height: trackH,
                            decoration: BoxDecoration(
                              color: tint.ink,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment(frac.clamp(0.0, 1.0) * 2 - 1, 0),
                          child: Container(
                            width: thumb,
                            height: thumb,
                            decoration: BoxDecoration(
                              color: tint.ink,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(clock(shown), style: _timeStyle(tint)),
                Text(clock(total), style: _timeStyle(tint)),
              ],
            ),
          ],
        );
      },
    );
  }

  void _commit(int ms) {
    final f = _drag;
    setState(() => _drag = null);
    if (f != null) app.player.seek(Duration(milliseconds: (f * ms).round()));
  }
}

TextStyle _timeStyle(Tint tint) => ts(
  12,
  400,
  color: tint.ink2,
).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

class _LiveBar extends StatelessWidget {
  const _LiveBar({required this.tint});
  final Tint tint;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: Container(
          height: 4,
          color: tint.track,
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: 0.3,
            child: ColoredBox(color: tint.ink.withValues(alpha: 0.6)),
          ),
        ),
      ),
      const SizedBox(height: 6),
      StreamBuilder<Duration>(
        stream: app.player.positionStream,
        builder: (context, snap) => Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('On air', style: _timeStyle(tint)),
            Text(
              'Listening ${clock(snap.data ?? Duration.zero)}',
              style: _timeStyle(tint),
            ),
          ],
        ),
      ),
    ],
  );
}

class _SyncedLyrics extends StatefulWidget {
  const _SyncedLyrics({required this.lines, required this.tint});
  final List<LyricLine> lines;
  final Tint tint;

  @override
  State<_SyncedLyrics> createState() => _SyncedLyricsState();
}

class _SyncedLyricsState extends State<_SyncedLyrics> {
  late final _keys = [for (final _ in widget.lines) GlobalKey()];
  StreamSubscription<Duration>? _sub;
  int _cur = -1;

  int _indexAt(Duration p) {
    var i = -1;
    for (var k = 0; k < widget.lines.length; k++) {
      if (widget.lines[k].start! <= p) i = k;
    }
    return i;
  }

  @override
  void initState() {
    super.initState();
    _cur = _indexAt(app.player.position);
    _sub = app.player.positionStream.listen((p) {
      final i = _indexAt(p);
      if (i == _cur) return;
      setState(() => _cur = i);
      _reveal();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  void _reveal() {
    final ctx = _cur < 0 ? null : _keys[_cur].currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.3,
      duration: const Duration(milliseconds: 600),
      curve: easeOut,
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tint = widget.tint;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, line) in widget.lines.indexed)
            Padding(
              key: _keys[i],
              padding: const EdgeInsets.only(bottom: 14),
              child: AnimatedScale(
                scale: i == _cur ? 1.04 : 1,
                alignment: Alignment.centerLeft,
                duration: const Duration(milliseconds: 400),
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 400),
                  style: ts(
                    22,
                    700,
                    display: true,
                    height: 1.25,
                    color: i == _cur
                        ? tint.ink
                        : (i < _cur ? tint.ink2 : tint.track),
                  ),
                  child: Text(line.text),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
