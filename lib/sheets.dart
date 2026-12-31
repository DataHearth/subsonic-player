import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'album.dart';
import 'app.dart';
import 'jam.dart';
import 'offline.dart';
import 'stream_check.dart';
import 'subsonic.dart';
import 'theme.dart';
import 'unwired.dart';
import 'widgets.dart';

Color danger(UT t) =>
    t.dark ? const Color(0xFFFF7B72) : const Color(0xFFB42318);

class _Header extends StatelessWidget {
  const _Header({
    required this.artId,
    required this.title,
    required this.sub,
    this.icon = Icons.music_note_rounded,
  });
  final String? artId;
  final IconData icon;
  final String title, sub;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Container(
      padding: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.line)),
      ),
      child: Row(
        children: [
          Cover(artId, size: 52, radius: 6, icon: icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(16, 700, color: t.tx),
                ),
                const SizedBox(height: 3),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(13, 400, color: t.tx2),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One action of a "more options" sheet.
class _ActionRow extends StatelessWidget {
  const _ActionRow(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Tap(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            SizedBox(width: 24, child: Icon(icon, size: 22, color: t.tx2)),
            const SizedBox(width: 16),
            Expanded(
              child: Text(label, style: ts(15, 500, color: t.tx)),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.text, {this.size = 22});
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: ts(size, 800, display: true, color: UT.of(context).tx));
}

// UNWIRED: Key and Energy are made up, shown only behind
// `app.has('analysis')`.
const _whyKey = 'E minor';
const _whyEnergy = 8;

Future<void> showWhySheet(BuildContext context) => showUtSheet(
  context,
  title: 'Why you’re hearing this',
  builder: (context) {
    final t = UT.of(context);
    final song = app.current;
    if (song == null) {
      return Text('Nothing is playing.', style: ts(14, 400, color: t.tx2));
    }
    final bpm = song.bpm ?? 0;
    Widget stat(String label, String value) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: t.s2,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label.toUpperCase(),
              style: ts(11, 600, color: t.tx3, spacing: 0.5),
            ),
            const SizedBox(height: 2),
            Text(value, style: ts(16, 700, color: t.tx)),
          ],
        ),
      ),
    );
    void leave(String what) {
      Navigator.pop(context);
      unwired(what);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Cover(song.coverArt, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(15, 700, color: t.tx),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(13, 400, color: t.tx2),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        for (final r in [?song.reason])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.auto_awesome_rounded, size: 16, color: t.acTx),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(r, style: ts(14, 400, color: t.tx, height: 1.45)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Row(
          spacing: 8,
          children: [
            if (bpm > 0) stat('Tempo', '$bpm BPM'),
            if (app.has('analysis')) ...[
              stat('Key', _whyKey),
              stat('Energy', '$_whyEnergy / 10'),
            ],
          ],
        ),
        // UNWIRED: the engine takes no feedback on a recommendation yet; no
        // engine lists `feedback`.
        if (app.has('feedback')) ...[
          const SizedBox(height: 16),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: PillButton(
                  'More like this',
                  onTap: () => leave('more like this'),
                ),
              ),
              Expanded(
                child: PillButton(
                  'Less like this',
                  filled: false,
                  onTap: () => leave('less like this'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Center(
            child: Tap(
              onTap: () => leave('excluding an artist from mixes'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Text(
                  'Don’t use this artist in my mixes',
                  style: ts(14, 600, color: t.tx2),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  },
);

enum _DeviceKind { phone, tv, laptop, speaker }

// UNWIRED: no cast or remote-playback backend; the device list is made up.
// The sheet opens only behind `app.has('devices')`.
const _devices = [
  ('This phone', 'Playing here', _DeviceKind.phone),
  ('Living room TV', 'Undertone · Android TV', _DeviceKind.tv),
  ('Desk', 'Undertone · Linux', _DeviceKind.laptop),
  ('Kitchen speaker', 'Chromecast', _DeviceKind.speaker),
  ('Hi-fi amplifier', 'UPnP / DLNA', _DeviceKind.speaker),
  ('Bedroom', 'AirPlay', _DeviceKind.speaker),
];

// UNWIRED: a Jam needs a server-side session and a web client; the code and
// the QR placeholder are made up, shown only behind `app.has('jam')`.
const _jamCode = 'HX4 92K';

/// UNWIRED: whether this device hosts a Jam, read only behind
/// `app.has('jam')`; kept here so the sheet reopens in the same state.
final _jamLive = ValueNotifier(false);

IconData _deviceIcon(_DeviceKind k) => switch (k) {
  _DeviceKind.phone => Icons.smartphone_rounded,
  _DeviceKind.tv => Icons.tv_rounded,
  _DeviceKind.laptop => Icons.laptop_rounded,
  _DeviceKind.speaker => Icons.speaker_rounded,
};

Future<void> showDevicesSheet(BuildContext context) =>
    showUtSheet(context, title: null, builder: (_) => const _DevicesBody());

enum _DevView { main, invite, settings }

class _DevicesBody extends StatefulWidget {
  const _DevicesBody();

  @override
  State<_DevicesBody> createState() => _DevicesBodyState();
}

class _DevicesBodyState extends State<_DevicesBody> {
  var _view = _DevView.main;

  void _endJam() {
    _jamLive.value = false;
    setState(() => _view = _DevView.main);
    toast('Jam ended');
  }

  Widget _back(UT t, String title) => Row(
    children: [
      Transform.translate(
        offset: const Offset(-12, 0),
        child: IconTap(
          Icons.arrow_back_rounded,
          label: 'Back',
          onTap: () => setState(() => _view = _DevView.main),
        ),
      ),
      Transform.translate(
        offset: const Offset(-16, 0),
        child: _SheetTitle(title, size: 20),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 520),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          switch (_view) {
            _DevView.main => _main(t),
            _DevView.invite => _invite(t),
            _DevView.settings => _settings(t),
          },
        ],
      ),
    );
  }

  Widget _main(UT t) {
    final cur = _devices[0];
    return ListenableBuilder(
      listenable: Listenable.merge([app, _jamLive]),
      builder: (context, _) {
        final canJam = app.has('jam');
        final jam = canJam && _jamLive.value;
        Widget pill(String label, IconData? icon, bool on, VoidCallback f) =>
            Tap(
              onTap: f,
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: on ? t.ac : t.s1,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 18, color: t.onAc),
                      const SizedBox(width: 8),
                    ],
                    Text(label, style: ts(14, 700, color: on ? t.onAc : t.tx)),
                  ],
                ),
              ),
            );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Current device', style: ts(13, 700, color: t.tx2)),
            const SizedBox(height: 12),
            if (!jam) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: t.acSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(_deviceIcon(cur.$3), size: 24, color: t.acTx),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(cur.$1, style: ts(16, 700, color: t.acTx)),
                          const SizedBox(height: 2),
                          Text(
                            'Undertone on this phone',
                            style: ts(12, 400, color: t.tx2),
                          ),
                        ],
                      ),
                    ),
                    EqBars(color: t.acTx, running: app.playing, size: 16),
                  ],
                ),
              ),
              if (canJam) ...[
                const SizedBox(height: 12),
                Tap(
                  onTap: () {
                    _jamLive.value = true;
                    setState(() => _view = _DevView.invite);
                    toast('Jam started');
                  },
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: t.tx3),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.group_add_rounded, size: 20, color: t.tx),
                        const SizedBox(width: 10),
                        Text('Start a Jam', style: ts(15, 700, color: t.tx)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Listen together. Friends join from their phone, no app needed.',
                  textAlign: TextAlign.center,
                  style: ts(12, 400, color: t.tx3),
                ),
              ],
            ] else
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: t.acSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.group_rounded, size: 24, color: t.acTx),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Jam', style: ts(16, 700, color: t.acTx)),
                              const SizedBox(height: 2),
                              Text(
                                '1 person · playing on ${cur.$1}',
                                style: ts(12, 400, color: t.tx2),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      spacing: 8,
                      children: [
                        pill(
                          'Invite',
                          Icons.qr_code_2_rounded,
                          true,
                          () => setState(() => _view = _DevView.invite),
                        ),
                        pill(
                          'Settings',
                          null,
                          false,
                          () => setState(() => _view = _DevView.settings),
                        ),
                        const Spacer(),
                        Tap(
                          onTap: _endJam,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 10,
                            ),
                            child: Text(
                              'End',
                              style: ts(14, 700, color: danger(t)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Text('Select a device', style: ts(13, 700, color: t.tx2)),
            const SizedBox(height: 12),
            for (final d in _devices.skip(1))
              MediaRow(
                onTap: () {
                  Navigator.pop(context);
                  unwired('casting');
                },
                minHeight: 56,
                gap: 14,
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: t.s2,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(_deviceIcon(d.$3), size: 22, color: t.tx),
                ),
                title: d.$1,
                sub: d.$2,
                subColor: t.tx3,
              ),
            if (canJam)
              Tap(
                onTap: () {
                  Navigator.pop(context);
                  pushRoot(context, const JamGuestScreen());
                },
                child: SizedBox(
                  height: 48,
                  child: Center(
                    child: Text(
                      'Preview what guests see',
                      style: ts(14, 600, color: t.acTx),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _invite(UT t) => Column(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Align(alignment: Alignment.centerLeft, child: _back(t, 'Invite to Jam')),
      const SizedBox(height: 14),
      // UNWIRED: a real QR code would encode the join link of the Jam session.
      Container(
        width: 216,
        height: 216,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const FittedBox(
          child: Icon(Icons.qr_code_2_rounded, color: Colors.black),
        ),
      ),
      const SizedBox(height: 14),
      Text(
        _jamCode,
        style: ts(28, 800, display: true, color: t.tx, spacing: 3),
      ),
      const SizedBox(height: 14),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: Text(
          'Friends scan this with their camera, or open the link and type the code. No app or account needed.',
          textAlign: TextAlign.center,
          style: ts(13, 400, color: t.tx2, height: 1.45),
        ),
      ),
      const SizedBox(height: 14),
      SizedBox(
        width: double.infinity,
        child: PillButton(
          'Share link',
          icon: Icons.share_rounded,
          onTap: () => unwired('sharing a Jam link'),
        ),
      ),
    ],
  );

  Widget _settings(UT t) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      Widget toggle(String key, String label, bool fallback, [String? sub]) =>
          SwitchRow(
            label,
            sub: sub,
            padding: EdgeInsets.zero,
            on: app.flag(key, fallback),
            onTap: () => app.setFlag(key, !app.flag(key, fallback)),
          );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _back(t, 'Jam settings'),
          const SizedBox(height: 6),
          Text('Guests can', style: ts(13, 700, color: t.tx2)),
          toggle(
            'jamControl',
            'Control playback',
            true,
            'Play, pause and skip',
          ),
          toggle('jamAdd', 'Add songs to the queue', true),
          toggle(
            'jamApprove',
            'Ask me before adding',
            false,
            'You approve each song',
          ),
          const SizedBox(height: 8),
          Tap(
            onTap: _endJam,
            child: Container(
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: danger(t)),
              ),
              child: Text('End Jam', style: ts(15, 700, color: danger(t))),
            ),
          ),
        ],
      );
    },
  );
}

Future<void> showSleepSheet(BuildContext context) => showUtSheet(
  context,
  title: 'Sleep timer',
  builder: (context) {
    final t = UT.of(context);

    Duration? endOfTrack() {
      final s = app.current;
      if (s == null) return null;
      final left = Duration(seconds: s.duration) - app.player.position;
      return left.isNegative ? Duration.zero : left;
    }

    Duration? endOfAlbum() {
      final left = endOfTrack();
      final s = app.current;
      if (left == null || s == null) return null;
      var total = left;
      for (var i = app.index + 1; i < app.queue.length; i++) {
        final n = app.queue[i];
        if (n.albumId == null || n.albumId != s.albumId) break;
        total += Duration(seconds: n.duration);
      }
      return total;
    }

    final options = <(String, Duration? Function())>[
      ('Off', () => null),
      ('15 min', () => const Duration(minutes: 15)),
      ('30 min', () => const Duration(minutes: 30)),
      ('45 min', () => const Duration(minutes: 45)),
      ('1 hour', () => const Duration(hours: 1)),
      ('End of track', endOfTrack),
      ('End of album', endOfAlbum),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (label, after) in options)
          Tap(
            onTap: () {
              final d = after();
              if (label != 'Off' && d == null) {
                toast('Nothing is playing');
              } else {
                app.setSleep(label, d);
              }
              Navigator.pop(context);
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: ts(
                        16,
                        500,
                        color: app.sleepLabel == label ? t.acTx : t.tx,
                      ),
                    ),
                  ),
                  if (app.sleepLabel == label)
                    Icon(Icons.check_rounded, size: 22, color: t.acTx),
                ],
              ),
            ),
          ),
      ],
    );
  },
);

const _eqPresets = {
  'Flat': [0, 0, 0, 0, 0],
  'Bass': [6, 3, 0, 0, 1],
  'Metal': [4, -1, -2, 2, 4],
  'Vocal': [-2, 0, 3, 3, 0],
  'Late night': [2, 1, 0, -2, -4],
};
const _eqHz = ['60 Hz', '250', '1k', '4k', '12k'];

Future<void> showEqSheet(BuildContext context) async {
  if (!AppState.hasEq) return toast('The equalizer only exists on Android');
  await _eqSheet(context);
}

Future<void> _eqSheet(BuildContext context) =>
    showUtSheet(context, title: null, builder: (_) => const _EqBody());

class _EqBody extends StatefulWidget {
  const _EqBody();

  @override
  State<_EqBody> createState() => _EqBodyState();
}

class _EqBodyState extends State<_EqBody> {
  static const _custom = 'Custom', _maxDb = 12, _half = 60.0;

  late var _on = app.flag('eqOn', true);
  late var _preset = app.str('eqPreset', 'Flat');
  late var _gains = app.eqGains;
  bool _dragging = false;

  void _set(String preset, List<int> gains) {
    setState(() {
      _preset = preset;
      _gains = gains;
    });
    app.setStr('eqPreset', preset);
    app.setStr('eqGains', gains.join(','));
    app.applyEq();
  }

  void _drag(int band, double y) {
    final db = ((_half - y) / _half * _maxDb).round().clamp(-_maxDb, _maxDb);
    if (db == _gains[band] && _preset == _custom) return;
    _set(_custom, [..._gains]..[band] = db);
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final gains = _gains;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const _SheetTitle('Equalizer'),
            Semantics(
              toggled: _on,
              label: 'Equalizer on',
              child: Tap(
                onTap: () {
                  setState(() => _on = !_on);
                  app.setFlag('eqOn', _on);
                  app.applyEq();
                },
                child: SizedBox(
                  height: 44,
                  child: Center(child: UtSwitch(_on)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 8,
            children: [
              for (final p in _eqPresets.keys)
                UtChip(
                  p,
                  on: _preset == p,
                  onTap: () => _set(p, _eqPresets[p]!),
                ),
              UtChip(
                _custom,
                on: _preset == _custom,
                onTap: () => _set(_custom, _gains),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: _on ? 1 : 0.4,
          child: Row(
            children: [
              for (var i = 0; i < gains.length; i++)
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '${gains[i] > 0 ? '+' : ''}${gains[i]} dB',
                        style: ts(12, 700, color: t.tx),
                      ),
                      const SizedBox(height: 8),
                      Semantics(
                        slider: true,
                        label: _eqHz[i],
                        value: '${gains[i]} dB',
                        onIncrease: () => _set(
                          _custom,
                          [..._gains]
                            ..[i] = (_gains[i] + 1).clamp(-_maxDb, _maxDb),
                        ),
                        onDecrease: () => _set(
                          _custom,
                          [..._gains]
                            ..[i] = (_gains[i] - 1).clamp(-_maxDb, _maxDb),
                        ),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (d) => _drag(i, d.localPosition.dy),
                          onVerticalDragStart: (d) {
                            _dragging = true;
                            _drag(i, d.localPosition.dy);
                          },
                          onVerticalDragUpdate: (d) =>
                              _drag(i, d.localPosition.dy),
                          onVerticalDragEnd: (_) => _dragging = false,
                          onVerticalDragCancel: () => _dragging = false,
                          child: Center(
                            child: Container(
                              width: 8,
                              height: _half * 2,
                              decoration: BoxDecoration(
                                color: t.s3,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  AnimatedPositioned(
                                    // The fill sticks to the finger; only a
                                    // preset change glides.
                                    duration: _dragging
                                        ? Duration.zero
                                        : const Duration(milliseconds: 350),
                                    curve: easeOut,
                                    left: 0,
                                    right: 0,
                                    bottom: gains[i] >= 0 ? _half : null,
                                    top: gains[i] < 0 ? _half : null,
                                    height: gains[i].abs() / _maxDb * _half,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: t.ac,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: -8,
                                    right: -8,
                                    top: _half - 1,
                                    height: 2,
                                    child: ColoredBox(color: t.tx3),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(_eqHz[i], style: ts(11, 400, color: t.tx3)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Applies after ReplayGain (album mode). Gapless playback stays on.',
          style: ts(12, 400, color: t.tx3, height: 1.45),
        ),
      ],
    );
  }
}

/// UNWIRED: the profiles are sample data; the sheet opens only behind
/// `app.has('profiles')`.
Future<void> showProfilesSheet(BuildContext context) => showUtSheet(
  context,
  title: null,
  builder: (context) {
    final t = UT.of(context);
    final user = app.api?.user ?? '';
    void leave(String what) {
      Navigator.pop(context);
      unwired(what);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SheetTitle('Who’s listening?'),
        const SizedBox(height: 4),
        Text(
          'Each profile keeps its own history, mixes and recommendations.',
          style: ts(13, 400, color: t.tx2, height: 1.45),
        ),
        const SizedBox(height: 8),
        for (final (i, p) in profiles.indexed)
          MediaRow(
            onTap: () => leave('listening profiles'),
            gap: 14,
            leading: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.bg ?? t.ac,
                shape: BoxShape.circle,
              ),
              child: Text(
                i == 0 && user.isNotEmpty ? user[0].toUpperCase() : p.initial,
                style: ts(17, 700, color: p.ink ?? t.onAc),
              ),
            ),
            title: i == 0 && user.isNotEmpty ? user : p.name,
            sub: p.sub,
            subColor: t.tx3,
            trailing: [
              if (i == 0) Icon(Icons.check_rounded, size: 22, color: t.acTx),
            ],
          ),
        Tap(
          onTap: () => leave('adding a profile'),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: t.tx3),
                  ),
                  child: Icon(Icons.add_rounded, size: 22, color: t.acTx),
                ),
                const SizedBox(width: 14),
                Text('Add profile', style: ts(15, 600, color: t.acTx)),
              ],
            ),
          ),
        ),
      ],
    );
  },
);

String _clock(int seconds) {
  final s = seconds % 60;
  return '${seconds ~/ 60}:${s.toString().padLeft(2, '0')}';
}

/// Exactly one of [song] and [album] is given.
Future<void> showInfoSheet(BuildContext context, {Song? song, Album? album}) =>
    showUtSheet(
      context,
      title: null,
      builder: (context) {
        final t = UT.of(context);
        final genre = song?.genre ?? album?.genre ?? '';
        final albumFormat = album?.songs.firstOrNull?.format ?? '';
        final rows = <(String, String)>[
          if (album != null) ...[
            ('Artist', album.artist),
            if (album.year != null) ('Year', '${album.year}'),
            ('Length', tracksMeta(album.songCount, album.duration)),
            if (albumFormat.isNotEmpty) ('Format', albumFormat),
          ],
          if (song != null && song.album.isNotEmpty)
            (
              'Album',
              song.year == null ? song.album : '${song.album} (${song.year})',
            ),
          if (genre.isNotEmpty) ('Genre', genre),
          if (song != null && song.format.isNotEmpty)
            (
              'Format',
              song.bitRate != null && !song.format.endsWith('${song.bitRate}')
                  ? '${song.format} · ${song.bitRate} kbps'
                  : song.format,
            ),
          if (song != null && song.duration > 0)
            ('Length', _clock(song.duration)),
          if ((song?.bpm ?? 0) > 0) ('Tempo', '${song!.bpm} BPM'),
          (
            'Downloaded',
            (song != null
                    ? app.offlineFile(song) != null
                    : app.isDownloaded('album:${album!.id}'))
                ? 'Yes'
                : 'No',
          ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              artId: song?.coverArt ?? album!.coverArt,
              title: song?.title ?? album!.name,
              sub: song?.artist ?? 'Album · ${album!.artist}',
            ),
            const SizedBox(height: 4),
            for (final (label, value) in rows)
              Container(
                constraints: const BoxConstraints(minHeight: 40),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: t.line)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    SizedBox(
                      width: 104,
                      child: Text(label, style: ts(13, 400, color: t.tx3)),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        value,
                        style: ts(14, 400, color: t.tx, height: 1.4).copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );

/// Exactly one of [song], [album] and [playlist] is given. Deleting the
/// playlist pops the screen that asked, with `true`.
Future<void> showMoreSheet(
  BuildContext context, {
  Song? song,
  Album? album,
  Pack? playlist,
}) => showUtSheet(
  context,
  title: null,
  builder: (_) =>
      _MoreBody(caller: context, song: song, album: album, playlist: playlist),
);

class _MoreBody extends StatefulWidget {
  const _MoreBody({required this.caller, this.song, this.album, this.playlist});
  final BuildContext caller;
  final Song? song;
  final Album? album;
  final Pack? playlist;

  @override
  State<_MoreBody> createState() => _MoreBodyState();
}

class _MoreBodyState extends State<_MoreBody> {
  Future<List<Playlist>>? _playlists;

  /// The album with its songs: one taken from a list comes without them.
  Future<Album> _album() async {
    final a = widget.album!;
    return a.songs.isNotEmpty ? a : app.api!.album(a.id);
  }

  Future<List<Song>> _songs() async =>
      widget.playlist?.songs ??
      (widget.song != null ? [widget.song!] : (await _album()).songs);

  Future<Pack> _pack() async =>
      widget.playlist ??
      (widget.song != null
          ? Pack.song(widget.song!)
          : Pack.album(await _album()));

  Future<void> _run(Future<void> Function() job) async {
    Navigator.pop(context);
    try {
      await job();
    } on SubsonicError catch (e) {
      toast(e.message);
    }
  }

  void _open(Widget page) {
    final caller = widget.caller;
    Navigator.pop(context);
    if (caller.mounted) push(caller, page);
  }

  void _addToPlaylist(Playlist p) => _run(() async {
    final songs = await _songs();
    await app.api!.addToPlaylist(p.id, [for (final s in songs) s.id]);
    toast('Added to ${p.name}');
  });

  List<(IconData, String, VoidCallback)> _actions() {
    final song = widget.song;
    final album = widget.album;
    final pl = widget.playlist;
    final artistId = song?.artistId ?? album?.artistId;
    // Only a playlist kept on the server has an id to share or delete.
    final plId = pl != null && pl.key.startsWith('playlist:')
        ? pl.key.substring('playlist:'.length)
        : null;
    final shareId = song?.id ?? album?.id ?? plId;
    final dlKey =
        pl?.key ?? (song != null ? 'song:${song.id}' : 'album:${album!.id}');
    return [
      (
        Icons.playlist_play_rounded,
        'Play next',
        () => _run(() async {
          for (final s in (await _songs()).reversed) {
            app.playNext(s);
          }
          toast('Will play next');
        }),
      ),
      (
        Icons.queue_music_rounded,
        'Add to queue',
        () => _run(() async {
          for (final s in await _songs()) {
            app.addToQueue(s);
          }
          toast('Added to queue');
        }),
      ),
      if (pl == null) ...[
        (
          (song?.starred ?? album!.starred)
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded,
          (song?.starred ?? album!.starred)
              ? 'Remove from liked'
              : 'Add to liked',
          () => _run(
            () => song != null
                ? app.toggleStar(song)
                : app.toggleStarAlbum(album!),
          ),
        ),
        (
          Icons.playlist_add_rounded,
          'Add to playlist',
          () => setState(() => _playlists = app.api!.playlists()),
        ),
      ],
      if (song?.albumId != null)
        (
          Icons.album_rounded,
          'Go to album',
          () => _open(AlbumScreen(song!.albumId!)),
        ),
      if (artistId != null)
        (
          Icons.person_rounded,
          'Go to artist',
          () => _open(ArtistScreen(artistId)),
        ),
      if (pl == null)
        (
          Icons.sensors_rounded,
          'Start radio from this ${song != null ? 'song' : 'album'}',
          () => _run(
            () => app.startRadio(
              song?.id ?? album!.id,
              song?.title ?? album!.name,
              first: song,
              genre: song?.genre ?? album?.genre,
            ),
          ),
        ),
      (
        Icons.download_rounded,
        app.isDownloaded(dlKey) ? 'Remove download' : 'Download',
        () => _run(() async => app.toggleDownload(await _pack())),
      ),
      if (shareId != null)
        (
          Icons.share_rounded,
          'Share',
          () => _run(() async {
            final url = await app.api!.share(shareId);
            await Clipboard.setData(ClipboardData(text: url));
            toast('Link copied');
          }),
        ),
      if (pl == null)
        (
          Icons.info_outline_rounded,
          song != null ? 'Track info' : 'Album info',
          () async {
            final caller = widget.caller;
            Navigator.pop(context);
            try {
              final full = song == null ? await _album() : null;
              if (caller.mounted) {
                showInfoSheet(caller, song: song, album: full);
              }
            } on SubsonicError catch (e) {
              toast(e.message);
            }
          },
        ),
      if (plId != null)
        (
          Icons.delete_outline_rounded,
          'Delete playlist',
          () => _run(() async {
            final caller = widget.caller;
            await app.api!.deletePlaylist(plId);
            app.removeDownload(pl!.key);
            toast('Playlist deleted');
            if (caller.mounted) Navigator.of(caller).pop(true);
          }),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final song = widget.song;
    final album = widget.album;
    final pl = widget.playlist;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(
          artId: song?.coverArt ?? album?.coverArt ?? pl?.coverArt,
          title: song?.title ?? album?.name ?? pl!.title,
          sub: song != null
              ? [song.artist, song.album].where((s) => s.isNotEmpty).join(' · ')
              : album != null
              ? 'Album · ${album.artist}'
              : 'Playlist · ${pl!.songs.length} ${pl.songs.length == 1 ? 'song' : 'songs'}',
        ),
        const SizedBox(height: 4),
        if (_playlists case final future?)
          Loader<List<Playlist>>(
            future: future,
            builder: (context, list) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Transform.translate(
                      offset: const Offset(-12, 0),
                      child: IconTap(
                        Icons.arrow_back_rounded,
                        label: 'Back',
                        onTap: () => setState(() => _playlists = null),
                      ),
                    ),
                    Transform.translate(
                      offset: const Offset(-16, 0),
                      child: Text(
                        'Add to playlist',
                        style: ts(15, 700, color: t.tx),
                      ),
                    ),
                  ],
                ),
                if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No playlists yet.',
                      style: ts(14, 400, color: t.tx2),
                    ),
                  ),
                for (final p in list)
                  Tap(
                    onTap: () => _addToPlaylist(p),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 52),
                      child: Row(
                        children: [
                          Cover(p.coverArt, size: 40),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ts(15, 500, color: t.tx),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          )
        else
          for (final (icon, label, tap) in _actions())
            _ActionRow(icon, label, tap),
      ],
    );
  }
}

Future<bool?> showCreateSheet(BuildContext context) => showUtSheet<bool>(
  context,
  title: 'New playlist',
  builder: (_) => const _CreateBody(),
);

class _CreateBody extends StatefulWidget {
  const _CreateBody();

  @override
  State<_CreateBody> createState() => _CreateBodyState();
}

class _CreateBodyState extends State<_CreateBody> {
  final _name = TextEditingController();
  var _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_busy) return;
    setState(() => _busy = true);
    final name = _name.text.trim();
    try {
      await app.api!.createPlaylist(name.isEmpty ? 'New playlist' : name);
      if (mounted) Navigator.pop(context, true);
    } on SubsonicError catch (e) {
      toast(e.message);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Name', style: ts(13, 600, color: t.tx2)),
        const SizedBox(height: 8),
        UtField(
          controller: _name,
          hint: 'My playlist',
          onSubmitted: (_) => _create(),
        ),
        const SizedBox(height: 14),
        PillButton('Create', onTap: _busy ? null : _create),
        const SizedBox(height: 14),
        Tap(
          onTap: () {
            Navigator.pop(context, false);
            tab.value = 3;
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: t.s3,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    size: 22,
                    color: t.acTx,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Smart playlist instead',
                        style: ts(15, 600, color: t.tx),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Fills itself from rules: tempo, energy, rating, last played',
                        style: ts(12, 400, color: t.tx3),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 22, color: t.tx3),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Adds an internet radio station, or changes [station] when it is given.
Future<void> showStationSheet(BuildContext context, [Station? station]) =>
    showUtSheet<void>(
      context,
      title: station == null ? 'Add a station' : 'Edit station',
      builder: (_) => _StationBody(station),
    );

class _StationBody extends StatefulWidget {
  const _StationBody(this.station);
  final Station? station;

  @override
  State<_StationBody> createState() => _StationBodyState();
}

class _StationBodyState extends State<_StationBody> {
  late final _name = TextEditingController(text: widget.station?.name);
  late final _url = TextEditingController(text: widget.station?.streamUrl);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    super.dispose();
  }

  /// The link whose check raised a doubt: it is saved if asked again.
  String? _doubted;

  Future<void> _save() async {
    var url = _url.text.trim();
    final old = widget.station;
    // Not checked for a new name alone, nor once the user insists.
    if (url != old?.streamUrl && url != _doubted) {
      setState(() {
        _busy = true;
        _error = null;
      });
      final found = await checkStream(url);
      if (!mounted) return;
      if (found.problem != null) {
        return setState(() {
          _busy = false;
          _error = found.problem;
          _doubted = found.refused ? null : url;
        });
      }
      url = found.url;
    }
    final typed = _name.text.trim();
    final name = typed.isEmpty ? old?.name ?? 'My station' : typed;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (old == null) {
        await app.api!.createStation(name, url);
      } else {
        final station = Station(old.id, name, url, old.homePageUrl);
        await app.api!.updateStation(station);
        app.stationChanged(station);
      }
    } on SubsonicError catch (e) {
      if (!mounted) return toast(e.message);
      return setState(() {
        _busy = false;
        _error = e.message;
      });
    }
    app.fresh.value++;
    toast(old == null ? 'Station added' : 'Station saved');
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final adding = widget.station == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Name', style: ts(13, 600, color: t.tx2)),
        const SizedBox(height: 8),
        UtField(controller: _name, hint: widget.station?.name ?? 'My station'),
        const SizedBox(height: 14),
        Text('Stream URL', style: ts(13, 600, color: t.tx2)),
        const SizedBox(height: 8),
        UtField(
          controller: _url,
          hint: 'https://stream.example.org/live.mp3',
          keyboard: TextInputType.url,
          onChanged: (_) {
            if (_error == null) return;
            setState(() => _error = _doubted = null);
          },
        ),
        const SizedBox(height: 14),
        Text(
          'Saved on your server as an internet radio station, so every Undertone app sees it.',
          style: ts(12, 400, color: t.tx3, height: 1.45),
        ),
        if (_error != null) _SheetError(_error!),
        const SizedBox(height: 14),
        PillButton(
          _doubted != null
              ? 'Save anyway'
              : adding
              ? 'Add station'
              : 'Save',
          onTap: _busy ? null : _save,
        ),
      ],
    );
  }
}

class _SheetError extends StatelessWidget {
  const _SheetError(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      text,
      style: ts(13, 500, color: danger(UT.of(context)), height: 1.4),
    ),
  );
}

/// What can be done with an internet radio station of the server.
Future<void> showStationMoreSheet(BuildContext context, Station station) =>
    showUtSheet<void>(
      context,
      builder: (_) => _StationMoreBody(caller: context, station: station),
    );

class _StationMoreBody extends StatefulWidget {
  const _StationMoreBody({required this.caller, required this.station});
  final BuildContext caller;
  final Station station;

  @override
  State<_StationMoreBody> createState() => _StationMoreBodyState();
}

class _StationMoreBodyState extends State<_StationMoreBody> {
  /// Deleting asks first: the station goes for every user of the server, and
  /// its URL with it.
  bool _deleting = false;
  bool _busy = false;
  String? _error;

  void _edit() {
    final caller = widget.caller;
    Navigator.pop(context);
    if (caller.mounted) showStationSheet(caller, widget.station);
  }

  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await app.api!.deleteStation(widget.station.id);
    } on SubsonicError catch (e) {
      if (!mounted) return toast(e.message);
      return setState(() {
        _busy = false;
        _error = e.message;
      });
    }
    app.stationDeleted(widget.station.id);
    app.fresh.value++;
    toast('Station deleted');
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final s = widget.station;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(
          artId: null,
          title: s.name,
          sub: s.streamUrl,
          icon: Icons.sensors_rounded,
        ),
        const SizedBox(height: 4),
        if (!_deleting) ...[
          _ActionRow(Icons.edit_outlined, 'Edit station', _edit),
          _ActionRow(
            Icons.delete_outline_rounded,
            'Delete station',
            () => setState(() => _deleting = true),
          ),
        ] else ...[
          const SizedBox(height: 8),
          Text(
            'Delete this station from your server? It goes for everyone who uses it.',
            style: ts(14, 400, color: t.tx2, height: 1.45),
          ),
          if (_error != null) _SheetError(_error!),
          const SizedBox(height: 14),
          PillButton('Delete', onTap: _busy ? null : _delete),
          const SizedBox(height: 8),
          PillButton(
            'Keep it',
            filled: false,
            onTap: _busy ? null : () => Navigator.pop(context),
          ),
        ],
      ],
    );
  }
}

/// The user's initial, which opens the profiles when the engine has them.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key});

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final user = app.api?.user.trim() ?? '';
    final avatar = SizedBox(
      width: 44,
      height: 44,
      child: Center(
        child: Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: t.ac, shape: BoxShape.circle),
          child: Text(
            user.isEmpty ? '?' : user[0].toUpperCase(),
            style: ts(15, 700, color: t.onAc),
          ),
        ),
      ),
    );
    if (!app.has('profiles')) return avatar;
    return Tap(
      onTap: () => showProfilesSheet(context),
      label: 'Switch profile',
      child: avatar,
    );
  }
}
