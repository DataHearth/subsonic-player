import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'sheets.dart';
import 'subsonic.dart';
import 'theme.dart';
import 'widgets.dart';

class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final tint = app.tint(t);
        final song = app.current;
        final upNext = app.upNext;
        final live = app.live != null;

        Widget heading(String text, double top) => Padding(
          padding: EdgeInsets.fromLTRB(0, top, 0, 4),
          child: Text(
            text.toUpperCase(),
            style: ts(13, 700, color: tint.ink2, spacing: 0.6),
          ),
        );

        return Scaffold(
          backgroundColor: t.bg,
          body: AnimatedContainer(
            duration: const Duration(milliseconds: 500),
            color: tint.bg,
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                children: [
                  SizedBox(
                    height: 48,
                    child: Row(
                      children: [
                        Transform.translate(
                          offset: const Offset(-8, 0),
                          child: IconTap(
                            Icons.keyboard_arrow_down_rounded,
                            size: 30,
                            color: tint.ink,
                            label: 'Back to player',
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'Queue',
                            textAlign: TextAlign.center,
                            style: ts(16, 700, color: tint.ink),
                          ),
                        ),
                        if (app.has('devices'))
                          Transform.translate(
                            offset: const Offset(8, 0),
                            child: IconTap(
                              Icons.group_outlined,
                              size: 22,
                              color: tint.ink,
                              label: 'Jam and devices',
                              onTap: () => showDevicesSheet(context),
                            ),
                          )
                        else
                          const SizedBox(width: 44),
                      ],
                    ),
                  ),
                  if (!live && song != null) ...[
                    heading('Now playing', 8),
                    SizedBox(
                      height: 60,
                      child: Row(
                        children: [
                          Cover(song.coverArt, size: 48),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TwoLine(
                              song.title,
                              song.artist,
                              weight: 700,
                              color: app.dynamicColor ? tint.ink : t.acTx,
                              subColor: tint.ink2,
                            ),
                          ),
                          StreamBuilder<bool>(
                            stream: app.player.playingStream,
                            builder: (_, snap) => EqBars(
                              color: app.dynamicColor ? tint.ink : t.acTx,
                              running: snap.data ?? app.playing,
                            ),
                          ),
                        ],
                      ),
                    ),
                    heading('Next from ${app.from}', 16),
                  ],
                  for (final s in upNext) _row(context, tint, s),
                  if (live || upNext.isEmpty)
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 8),
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: tint.chip,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        live
                            ? 'The queue is not used while a radio station plays.'
                            : app.has('continuation')
                            ? 'Nothing else queued. Radio will keep going with similar music.'
                            : 'Nothing else queued.',
                        textAlign: TextAlign.center,
                        style: ts(14, 400, height: 1.45, color: tint.ink2),
                      ),
                    ),
                  if (!live && upNext.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Swipe a song to the left to remove it',
                        textAlign: TextAlign.center,
                        style: ts(12, 400, color: tint.ink2),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _row(BuildContext context, Tint tint, Song song) {
    final at = app.queue.indexOf(song);
    final why = app.has('continuation');
    final reason = why ? song.reason : null;
    return ClipRRect(
      key: ValueKey('$at-${song.id}'),
      borderRadius: BorderRadius.circular(10),
      child: Dismissible(
        key: ValueKey('d$at-${song.id}'),
        direction: DismissDirection.endToStart,
        dismissThresholds: const {DismissDirection.endToStart: 0.28},
        onDismissed: (_) {
          final i = app.queue.indexOf(song);
          app.removeAt(i);
          toast(
            'Removed “${song.title}”',
            action: 'Undo',
            onAction: () => app.insertAt(i, song),
          );
        },
        background: Container(
          color: const Color(0xFFD92D20),
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: Colors.white,
              ),
              const SizedBox(width: 8),
              Text('Remove', style: ts(13, 700, color: Colors.white)),
            ],
          ),
        ),
        child: Container(
          color: tint.bg,
          constraints: const BoxConstraints(minHeight: 64),
          child: Row(
            children: [
              Expanded(
                child: MediaRow(
                  onTap: () => app.jumpTo(app.queue.indexOf(song)),
                  minHeight: 64,
                  leading: Cover(song.coverArt, size: 48),
                  title: song.title,
                  sub: reason == null
                      ? song.artist
                      : '${song.artist} · $reason',
                  isNew: why && song.isNew,
                  labelGap: 3,
                  color: tint.ink,
                  subColor: tint.ink2,
                ),
              ),
              SizedBox(
                width: 32,
                child: Icon(
                  Icons.drag_handle_rounded,
                  size: 20,
                  color: tint.ink2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
