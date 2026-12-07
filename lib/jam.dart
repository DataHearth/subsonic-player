import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'theme.dart';
import 'widgets.dart';

typedef _Track = ({String title, String artist, String reason});

// UNWIRED: a Jam needs a server-side session; guests would see the host's real
// queue. Everything shown here is made up, and opens only from the devices
// sheet, behind `app.has('jam')`.
const _jamNow = (title: 'Eagle Fly Free', artist: 'Helloween', pct: 0.34);
const _jamNext = <_Track>[
  (
    title: 'Rebellion in Dreamland',
    artist: 'Gamma Ray',
    reason: 'added by the host',
  ),
  (title: 'Black Diamond', artist: 'Stratovarius', reason: 'added by the host'),
  (title: 'Walk This Way', artist: 'Aerosmith', reason: 'added by the host'),
];
const _jamPool = <_Track>[
  (title: 'Sweet Emotion', artist: 'Aerosmith', reason: ''),
  (title: 'Aces High', artist: 'Iron Maiden', reason: ''),
  (title: 'I Want Out', artist: 'Helloween', reason: ''),
  (title: 'Bright Eyes', artist: 'Blind Guardian', reason: ''),
];
const _jamArt = Color(0xFFD9573B);

class JamGuestScreen extends StatefulWidget {
  const JamGuestScreen({super.key});

  @override
  State<JamGuestScreen> createState() => _JamGuestScreenState();
}

class _JamGuestScreenState extends State<JamGuestScreen> {
  var _live = false;
  var _playing = true;
  final _added = <String>{};
  final _extra = <_Track>[];

  void _add(_Track g) {
    if (_added.contains(g.title)) return;
    final host = app.api?.user ?? 'the host';
    setState(() => _added.add(g.title));
    if (app.flag('jamApprove')) {
      toast('Sent to $host for approval');
    } else {
      setState(
        () => _extra.add((
          title: g.title,
          artist: g.artist,
          reason: 'added by you',
        )),
      );
      toast('Added to the Jam');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final np = Tint.of(t, _jamArt);
    final host = app.api?.user ?? '';
    final canControl = app.flag('jamControl', true);
    final canAdd = app.flag('jamAdd', true);
    final up = [..._jamNext, ..._extra];

    Widget title(String s) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(s, style: ts(15, 700, color: t.tx)),
    );
    Widget round(IconData icon, double size, bool main, String label) => Tap(
      label: label,
      onTap: main ? () => setState(() => _playing = !_playing) : null,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: main ? t.ac : t.s2,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: main ? 30 : 26, color: main ? t.onAc : t.tx),
      ),
    );

    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: t.ac,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    Icons.graphic_eq_rounded,
                    size: 18,
                    color: t.onAc,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        host.isEmpty ? 'Jam' : '$host’s Jam',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ts(15, 700, color: t.tx),
                      ),
                      Text(
                        'Undertone · in your browser',
                        style: ts(12, 400, color: t.tx3),
                      ),
                    ],
                  ),
                ),
                if (_live) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: t.ac,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text('Live', style: ts(12, 700, color: t.acTx)),
                ],
                IconTap(
                  Icons.close_rounded,
                  label: 'Close',
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (!_live)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: t.s1,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  spacing: 10,
                  children: [
                    Text('No Jam running', style: ts(17, 700, color: t.tx)),
                    Text(
                      'This is what guests see after scanning the code. Start a Jam from the player to try it.',
                      textAlign: TextAlign.center,
                      style: ts(14, 400, color: t.tx2, height: 1.45),
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: PillButton(
                        'Start a Jam (as host)',
                        onTap: () {
                          setState(() => _live = true);
                          toast('Jam started');
                        },
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: np.bg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    const Cover(null, size: 72, radius: 6),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'NOW PLAYING',
                            style: ts(11, 700, color: np.ink2, spacing: 0.8),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _jamNow.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(16, 700, color: np.ink),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _jamNow.artist,
                            style: ts(13, 400, color: np.ink2),
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: _jamNow.pct,
                              minHeight: 3,
                              backgroundColor: np.track,
                              color: np.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (canControl)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 20,
                  children: [
                    round(Icons.skip_previous_rounded, 52, false, 'Previous'),
                    round(
                      _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      64,
                      true,
                      _playing ? 'Pause' : 'Play',
                    ),
                    round(Icons.skip_next_rounded, 52, false, 'Next'),
                  ],
                )
              else
                Text(
                  'The host has turned off playback control for guests.',
                  textAlign: TextAlign.center,
                  style: ts(13, 400, color: t.tx3),
                ),
              if (canAdd) ...[
                const SizedBox(height: 18),
                title('Add a song'),
                for (final g in _jamPool)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Row(
                      children: [
                        const Cover(null, size: 44),
                        const SizedBox(width: 12),
                        Expanded(child: TwoLine(g.title, g.artist)),
                        Tap(
                          label: 'Add ${g.title}',
                          onTap: () => _add(g),
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 44),
                            height: 36,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: _added.contains(g.title) ? t.s2 : t.ac,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Text(
                              _added.contains(g.title)
                                  ? (app.flag('jamApprove') ? 'Sent' : 'Added')
                                  : 'Add',
                              style: ts(
                                13,
                                700,
                                color: _added.contains(g.title)
                                    ? t.tx2
                                    : t.onAc,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 18),
              title('Up next'),
              for (final u in up.take(4))
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Row(
                    children: [
                      const Cover(null, size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              u.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ts(14, 600, color: t.tx),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${u.artist} · ${u.reason}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ts(12, 400, color: t.tx2),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
