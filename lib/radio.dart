import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'settings.dart';
import 'subsonic.dart';
import 'theme.dart';
import 'widgets.dart';

// UNWIRED: the "Audio analysis" percentage of the canvas, shown only behind
// `app.has('analysis')`. No Subsonic call reports how much of the library has
// tempo/key/energy analysis.
const _analysisPct = 92;

// UNWIRED: sample smart playlists copied from the canvas, shown only behind
// `app.has('smartPlaylists')`; the Subsonic API has no smart playlists (rules
// evaluated by the server).
const _smartSamples = [
  (
    'Fast & loud',
    '142 songs',
    'Above 160 BPM · energy 7+ · not played in 30 days',
  ),
  (
    'Forgotten gems',
    '67 songs',
    'Rated 4★ or more · last played over a year ago',
  ),
  (
    'Deep focus',
    '210 songs',
    'Jazz, jazzhop · energy 4 or less · instrumental',
  ),
];

// UNWIRED: rule chips of the "New smart playlist" sheet, nothing evaluates
// them; the sheet opens only behind `app.has('smartPlaylists')`.
const _smartRules = [
  'Above 160 BPM',
  'Energy 7+',
  'Energy 4 or less',
  'Rated 4★+',
  'Not played in 30 days',
  'In my library only',
];

const _discLabels = [
  'Mostly favourites',
  'Comfort zone',
  'Balanced',
  'Adventurous',
  'Uncharted',
];
const _energies = ['Calm', 'Steady', 'Driving', 'Intense'];
const _eras = {'70s': 1970, '80s': 1980, '90s': 1990, '00s': 2000};

const _stationPalette = [
  Color(0xFF2E4057),
  Color(0xFF3D2B56),
  Color(0xFF5B1A1A),
  Color(0xFF1B4965),
  Color(0xFF2F5D50),
  Color(0xFF4B3A78),
];

const _tempoMin = 60, _tempoMax = 220, _tempoGap = 10;

typedef _Seed = ({String id, String label, String? art});

String _summary({
  required List<String> seeds,
  required String energy,
  required int tempoLo,
  required int tempoHi,
  required Iterable<String> eras,
  required bool outside,
}) => [
  seeds.isEmpty ? 'Your taste' : seeds.join(', '),
  if (app.has('radios')) ...[energy, '$tempoLo–$tempoHi BPM'],
  eras.isEmpty ? 'any era' : eras.join(', '),
  if (outside && app.has('outside')) 'with new music',
].join(' · ');

class RadioScreen extends StatefulWidget {
  const RadioScreen({super.key});

  @override
  State<RadioScreen> createState() => _RadioScreenState();
}

class _RadioScreenState extends State<RadioScreen> with Refresh {
  List<_Seed> _seeds = [];
  int _discovery = app.engine?.prefs.discovery ?? 2;
  // UNWIRED: energy has no server counterpart.
  String _energy = 'Driving';
  int _tempoLo = 150, _tempoHi = 190;
  Set<String> _selectedEras = {'80s', '90s'};
  bool _starting = false;
  String _grabbed = '';
  late Future<List<Station>> _stations = _loadStations();

  Future<List<Station>> _loadStations() => app.api!.stations(kept: true);

  @override
  void reload() => _stations = _loadStations();

  bool get _outside => app.flag('radioOutside', true);

  List<String> get _erasInOrder => [
    for (final e in _eras.keys)
      if (_selectedEras.contains(e)) e,
  ];

  String get _defaultName =>
      '${_seeds.isEmpty ? 'My' : _seeds.first.label} radio';

  List<Map<String, dynamic>> _saved() {
    try {
      return [
        for (final r in jsonDecode(app.str('savedRadios', '[]')) as List)
          r as Map<String, dynamic>,
      ];
    } on Object {
      return [];
    }
  }

  String _savedSummary(Map<String, dynamic> r) => _summary(
    seeds: [for (final s in r['seeds'] as List) (s as Map)['label'] as String],
    energy: r['energy'] as String,
    tempoLo: r['tempoMin'] as int,
    tempoHi: r['tempoMax'] as int,
    eras: (r['eras'] as List).cast<String>(),
    outside: r['outside'] as bool,
  );

  Future<void> _addSeed() async {
    final seed = await _showSeedSheet(context, {for (final s in _seeds) s.id});
    if (seed != null && mounted) setState(() => _seeds = [..._seeds, seed]);
  }

  Future<void> _save() async {
    final name = await _showSaveSheet(
      context,
      hint: _defaultName,
      summary: _summary(
        seeds: [for (final s in _seeds) s.label],
        energy: _energy,
        tempoLo: _tempoLo,
        tempoHi: _tempoHi,
        eras: _erasInOrder,
        outside: _outside,
      ),
    );
    if (name == null) return;
    final radios = [
      ..._saved(),
      {
        'name': name.trim().isEmpty ? _defaultName : name.trim(),
        'seeds': [
          for (final s in _seeds) {'id': s.id, 'label': s.label, 'art': s.art},
        ],
        'discovery': _discovery,
        'discoveryChosen': _showsDiscovery,
        'energy': _energy,
        'tempoMin': _tempoLo,
        'tempoMax': _tempoHi,
        'eras': _erasInOrder,
        'outside': _outside,
      },
    ];
    app.setStr('savedRadios', jsonEncode(radios));
    toast('Radio saved to Your radios');
  }

  void _restore(Map<String, dynamic> r) {
    setState(() {
      _seeds = [
        for (final s in r['seeds'] as List)
          (
            id: (s as Map)['id'] as String,
            label: s['label'] as String,
            art: s['art'] as String?,
          ),
      ];
      // A radio saved before `discoveryChosen` existed always holds 2, the
      // level of a control its user could not see.
      _discovery = r['discoveryChosen'] == true
          ? r['discovery'] as int
          : app.engine?.prefs.discovery ?? 2;
      _energy = r['energy'] as String;
      _tempoLo = r['tempoMin'] as int;
      _tempoHi = r['tempoMax'] as int;
      _selectedEras = (r['eras'] as List).cast<String>().toSet();
    });
    app.setFlag('radioOutside', r['outside'] as bool);
    _start();
  }

  /// What the engine's radio is asked; null without that engine, and
  /// without a seed, which its radio cannot do without.
  RadioTuning? get _tuning => app.has('radio') && _seeds.isNotEmpty
      ? (
          seeds: [for (final s in _seeds) s.id],
          eras: [for (final e in _erasInOrder) _eras[e]!],
          discovery: _discovery,
        )
      : null;

  bool get _showsDiscovery => _tuning != null || app.has('radios');

  Future<List<Song>> _fetch(RadioTuning? tuning) async {
    final api = app.api!;
    if (tuning != null) return api.radio(tuning);
    final songs = <String, Song>{};
    for (final s in _seeds) {
      for (final song in await api.similarSongs(s.id)) {
        songs[song.id] = song;
      }
    }
    if (songs.isNotEmpty) return (songs.values.toList()..shuffle());
    final eras = _erasInOrder;
    if (eras.isEmpty) return api.randomSongs(size: 50);
    final perEra = (50 / eras.length).ceil();
    for (final e in eras) {
      final from = _eras[e]!;
      for (final song in await api.randomSongs(
        size: perEra,
        fromYear: from,
        toYear: from + 9,
      )) {
        songs[song.id] = song;
      }
    }
    return songs.values.toList()..shuffle();
  }

  Future<void> _start() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      final tuning = _tuning;
      var songs = await _fetch(tuning);
      // UNWIRED: most servers do not report BPM, so the tempo range only
      // filters songs that carry one; songs without a BPM are kept.
      if (app.has('radios')) {
        songs = [
          for (final s in songs)
            if (s.bpm == null ||
                s.bpm! <= 0 ||
                (s.bpm! >= _tempoLo && s.bpm! <= _tempoHi))
              s,
        ];
      }
      if (!mounted) return;
      if (songs.isEmpty) {
        toast('No songs match this radio');
      } else {
        await app.play(songs, from: 'Radio', radio: tuning);
      }
    } on SubsonicError catch (e) {
      toast(e.message);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _addStation() async {
    final r = await _showStationSheet(context);
    if (r == null) return;
    try {
      await app.api!.createStation(r.$1, r.$2);
      if (!mounted) return;
      setState(() => _stations = _loadStations());
      toast('Station added');
    } on SubsonicError catch (e) {
      toast(e.message);
    }
  }

  void _grabTempo(double dx, double width) {
    final v = (_tempoMin + (dx / width).clamp(0, 1) * (_tempoMax - _tempoMin))
        .round();
    final lowest = (v - _tempoLo).abs() <= (v - _tempoHi).abs();
    _grabbed = lowest ? 'min' : 'max';
    _dragTempo(v);
  }

  void _dragTempo(int v) => setState(() {
    if (_grabbed == 'min') {
      _tempoLo = v.clamp(_tempoMin, _tempoHi - _tempoGap);
    } else {
      _tempoHi = v.clamp(_tempoLo + _tempoGap, _tempoMax);
    }
  });

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final saved = _saved();
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 0),
                child: Row(
                  children: [
                    Expanded(child: Text('Radio', style: hTitle(t))),
                    IconTap(
                      Icons.settings_outlined,
                      label: 'Settings',
                      color: t.tx,
                      onTap: () => push(context, const SettingsScreen()),
                    ),
                  ],
                ),
              ),
              _seedsCard(t),
              _tuneCard(t),
              if (app.has('analysis')) _analysisCard(t),
              _section(t, 'Your radios', [
                for (final r in saved)
                  _row(
                    t,
                    tile: _tile(
                      const Color(0xFF2B5C8A),
                      const Icon(
                        Icons.graphic_eq_rounded,
                        size: 24,
                        color: Colors.white,
                      ),
                    ),
                    title: r['name'] as String,
                    sub: _savedSummary(r),
                    minHeight: 68,
                    onTap: () => _restore(r),
                  ),
                if (saved.isEmpty)
                  _note(
                    t,
                    'Tune a radio above and tap Save. It shows up here.',
                  ),
              ]),
              _liveSection(t),
              if (app.has('smartPlaylists')) _smartSection(t),
            ],
          ),
        );
      },
    );
  }

  Widget _card(UT t, List<Widget> children, {double gap = 12, double v = 16}) =>
      Container(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: v),
        decoration: BoxDecoration(
          color: t.s1,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: children,
        ),
      );

  Widget _seedsCard(UT t) => _card(t, [
    Text('START FROM', style: ts(13, 700, color: t.tx3, spacing: 0.6)),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final s in _seeds)
          Container(
            height: 40,
            padding: const EdgeInsets.only(left: 6),
            decoration: BoxDecoration(
              color: t.s2,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Cover(s.art, size: 28, radius: 14),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 200),
                  child: Text(
                    s.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(14, 600, color: t.tx),
                  ),
                ),
                IconTap(
                  Icons.close_rounded,
                  label: 'Remove ${s.label}',
                  color: t.tx2,
                  size: 14,
                  box: 32,
                  onTap: () => setState(
                    () => _seeds = [
                      for (final x in _seeds)
                        if (x.id != s.id) x,
                    ],
                  ),
                ),
              ],
            ),
          ),
        Tap(
          onTap: _addSeed,
          child: CustomPaint(
            painter: _DashedPill(t.tx3, 20),
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, size: 14, color: t.tx2),
                  const SizedBox(width: 6),
                  Text('Add seed', style: ts(14, 600, color: t.tx2)),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  ]);

  Widget _tuneCard(UT t) {
    Widget label(String l, [Widget? trailing]) => Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(l, style: ts(15, 700, color: t.tx)),
        ?trailing,
      ],
    );

    return _card(t, gap: 18, [
      if (_showsDiscovery)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            label(
              'Discovery',
              Text(_discLabels[_discovery], style: ts(13, 600, color: t.acTx)),
            ),
            Row(
              spacing: 6,
              children: [
                for (var i = 0; i < _discLabels.length; i++)
                  Expanded(
                    child: Tap(
                      label: _discLabels[i],
                      onTap: () => setState(() => _discovery = i),
                      child: SizedBox(
                        height: 36,
                        child: Center(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            height: 8,
                            decoration: BoxDecoration(
                              color: i <= _discovery ? t.ac : t.s3,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      if (app.has('radios')) ...[
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            label('Energy'),
            Row(
              spacing: 6,
              children: [
                for (final e in _energies)
                  SegBtn(
                    e,
                    on: _energy == e,
                    onTap: () => setState(() => _energy = e),
                  ),
              ],
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            label(
              'Tempo',
              Text(
                '$_tempoLo – $_tempoHi BPM',
                style: ts(
                  13,
                  600,
                  color: t.tx2,
                ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
            _tempoSlider(t),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final l in const ['60', '140', '220 BPM'])
                  Text(l, style: ts(11, 400, color: t.tx3)),
              ],
            ),
          ],
        ),
      ],
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          label('Era'),
          Row(
            spacing: 6,
            children: [
              for (final e in _eras.keys)
                SegBtn(
                  e,
                  on: _selectedEras.contains(e),
                  onTap: () => setState(
                    () => _selectedEras = _selectedEras.contains(e)
                        ? ({..._selectedEras}..remove(e))
                        : {..._selectedEras, e},
                  ),
                ),
            ],
          ),
        ],
      ),
      // UNWIRED: "outside my library" previews and the wishlist have no
      // Subsonic counterpart; the switch only stores the preference.
      if (app.has('outside'))
        SwitchRow(
          'Include music outside my library',
          sub: 'Plays 30 s previews you can add to your wishlist',
          on: _outside,
          padding: EdgeInsets.zero,
          onTap: () => app.setFlag('radioOutside', !_outside),
        ),
      Row(
        spacing: 8,
        children: [
          Expanded(
            child: PillButton('Save', filled: false, height: 52, onTap: _save),
          ),
          Expanded(
            flex: 2,
            child: PillButton(
              _starting ? 'Starting…' : 'Start radio',
              height: 52,
              onTap: _starting ? null : _start,
            ),
          ),
        ],
      ),
    ]);
  }

  Widget _tempoSlider(UT t) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        double at(int v) => (v - _tempoMin) / (_tempoMax - _tempoMin) * w;
        Widget thumb(int v, String which) => Positioned(
          left: at(v) - 12,
          top: 6,
          child: AnimatedScale(
            scale: _grabbed == which ? 1.2 : 1,
            duration: const Duration(milliseconds: 150),
            child: Semantics(
              slider: true,
              label: which == 'min' ? 'Minimum tempo' : 'Maximum tempo',
              value: '$v BPM',
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: t.ac,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: t.s1, spreadRadius: 4)],
                ),
              ),
            ),
          ),
        );

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _grabTempo(d.localPosition.dx, w),
          onTapUp: (_) => setState(() => _grabbed = ''),
          onHorizontalDragDown: (d) => _grabTempo(d.localPosition.dx, w),
          onHorizontalDragUpdate: (d) => _dragTempo(
            (_tempoMin +
                    (d.localPosition.dx / w).clamp(0, 1) *
                        (_tempoMax - _tempoMin))
                .round(),
          ),
          onHorizontalDragEnd: (_) => setState(() => _grabbed = ''),
          onHorizontalDragCancel: () => setState(() => _grabbed = ''),
          child: SizedBox(
            height: 36,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 16,
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: t.s3,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Positioned(
                  left: at(_tempoLo),
                  width: at(_tempoHi) - at(_tempoLo),
                  top: 16,
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: t.ac,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                thumb(_tempoLo, 'min'),
                thumb(_tempoHi, 'max'),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget _analysisCard(UT t) => _card(t, v: 14, gap: 10, [
    Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('Audio analysis', style: ts(14, 700, color: t.tx)),
        Text('$_analysisPct %', style: ts(13, 600, color: t.tx2)),
      ],
    ),
    Container(
      height: 6,
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: t.s3,
        borderRadius: BorderRadius.circular(3),
      ),
      child: FractionallySizedBox(
        widthFactor: _analysisPct / 100,
        child: Container(
          decoration: BoxDecoration(
            color: t.ac,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ),
    ),
    Text(
      'Tempo, key and energy for each track. Radio and smart playlists use them.',
      style: ts(12, 400, color: t.tx3, height: 1.4),
    ),
  ]);

  Widget _section(
    UT t,
    String title,
    List<Widget> children, {
    Widget? trailing,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 4,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: hSection(t)),
            ?trailing,
          ],
        ),
      ),
      ...children,
    ],
  );

  Widget _note(UT t, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: t.s1,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(text, style: ts(13, 400, color: t.tx2, height: 1.45)),
  );

  Widget _tile(Color bg, Widget child) => Container(
    width: 52,
    height: 52,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(8),
    ),
    child: child,
  );

  Widget _row(
    UT t, {
    required Widget tile,
    required String title,
    required String sub,
    required VoidCallback onTap,
    required double minHeight,
    bool onAir = false,
    Widget? trailing,
  }) => Tap(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Row(
        spacing: 12,
        children: [
          tile,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(15, 600, color: onAir ? t.acTx : t.tx),
                ),
                Text(
                  sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: ts(12, 400, color: t.tx2, height: 1.35),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    ),
  );

  Widget _addRow(UT t, String label, VoidCallback onTap) => Tap(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Row(
        spacing: 12,
        children: [
          CustomPaint(
            painter: _DashedPill(t.tx3, 8),
            child: SizedBox(
              width: 52,
              height: 52,
              child: Icon(Icons.add_rounded, size: 20, color: t.acTx),
            ),
          ),
          Text(label, style: ts(15, 600, color: t.acTx)),
        ],
      ),
    ),
  );

  Widget _liveSection(UT t) => _section(
    t,
    'Live radio',
    trailing: Text(
      'Internet radio from your server',
      style: ts(12, 400, color: t.tx3),
    ),
    [
      FutureBuilder<List<Station>>(
        future: _stations,
        builder: (context, snap) {
          if (snap.hasError) {
            return _note(t, '${snap.error}');
          }
          final stations = snap.data;
          if (stations == null) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              ),
            );
          }
          return Column(
            children: [
              for (final s in stations)
                _row(
                  t,
                  tile: _tile(
                    _stationPalette[s.name.codeUnits.fold<int>(
                          0,
                          (a, b) => a + b,
                        ) %
                        _stationPalette.length],
                    Text(
                      (s.name.length > 4 ? s.name.substring(0, 4) : s.name)
                          .toUpperCase(),
                      style: ts(13, 800, display: true, color: Colors.white)
                          .copyWith(
                            shadows: const [
                              Shadow(
                                color: Color(0x80000000),
                                offset: Offset(0, 1),
                                blurRadius: 3,
                              ),
                            ],
                          ),
                    ),
                  ),
                  title: s.name,
                  sub: Uri.tryParse(s.streamUrl)?.host ?? s.streamUrl,
                  minHeight: 64,
                  onAir: app.live?.id == s.id,
                  trailing: app.live?.id == s.id ? const _LiveBadge() : null,
                  onTap: () => app.playStation(s, stations),
                ),
            ],
          );
        },
      ),
      _addRow(t, 'Add a station', _addStation),
    ],
  );

  Widget _smartSection(UT t) => _section(t, 'Smart playlists', [
    for (final (name, count, rule) in _smartSamples)
      _row(
        t,
        tile: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: t.s3,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(Icons.auto_awesome_outlined, size: 22, color: t.acTx),
        ),
        title: '$name · $count',
        sub: rule,
        minHeight: 68,
        onTap: () => unwired('Smart playlists'),
      ),
    _addRow(t, 'New smart playlist', () => _showSmartSheet(context)),
  ]);
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: const Color(0xFFD92D20),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        Container(
          width: 5,
          height: 5,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
        ),
        Text('LIVE', style: ts(10, 800, color: Colors.white, spacing: 0.5)),
      ],
    ),
  );
}

class _DashedPill extends CustomPainter {
  _DashedPill(this.color, this.radius);
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 6) {
        canvas.drawPath(m.extractPath(d, d + 3), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedPill old) =>
      old.color != color || old.radius != radius;
}

Widget _labelled(UT t, String label, Widget field) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  spacing: 8,
  children: [
    Text(label, style: ts(13, 600, color: t.tx2)),
    field,
  ],
);

Future<_Seed?> _showSeedSheet(BuildContext context, Set<String> taken) =>
    showUtSheet<_Seed>(
      context,
      title: 'Add a seed',
      builder: (_) => _SeedSheet(taken),
    );

class _SeedSheet extends StatefulWidget {
  const _SeedSheet(this.taken);
  final Set<String> taken;

  @override
  State<_SeedSheet> createState() => _SeedSheetState();
}

class _SeedSheetState extends State<_SeedSheet> {
  Future<SearchResult>? _results;
  int _query = 0;

  void _search(String q) {
    final id = ++_query;
    if (q.trim().isEmpty) {
      setState(() => _results = null);
      return;
    }
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (!mounted || id != _query) return;
      setState(() => _results = app.api!.search(q.trim(), count: 5));
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    Widget option(
      String id,
      String label,
      String kind,
      String? art,
      double r,
    ) => MediaRow(
      onTap: () =>
          Navigator.of(context).pop<_Seed>((id: id, label: label, art: art)),
      minHeight: 56,
      gap: 14,
      leading: Cover(art, size: 40, radius: r),
      title: label,
      sub: kind,
      subColor: t.tx3,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        UtField(
          hint: 'Search an artist, album or song',
          autofocus: true,
          onChanged: _search,
        ),
        const SizedBox(height: 8),
        if (_results != null)
          Loader<SearchResult>(
            future: _results!,
            builder: (context, r) {
              final rows = [
                for (final a in r.artists)
                  if (!widget.taken.contains(a.id))
                    option(a.id, a.name, 'Artist', a.coverArt, 20),
                for (final a in r.albums)
                  if (!widget.taken.contains(a.id))
                    option(a.id, a.name, 'Album · ${a.artist}', a.coverArt, 4),
                for (final s in r.songs)
                  if (!widget.taken.contains(s.id))
                    option(s.id, s.title, 'Song · ${s.artist}', s.coverArt, 4),
              ];
              if (rows.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Nothing found',
                    style: ts(14, 400, color: t.tx2),
                  ),
                );
              }
              return Column(children: rows);
            },
          ),
      ],
    );
  }
}

Future<String?> _showSaveSheet(
  BuildContext context, {
  required String hint,
  required String summary,
}) => showUtSheet<String>(
  context,
  title: 'Save this radio',
  builder: (_) => _SaveSheet(hint: hint, summary: summary),
);

class _SaveSheet extends StatefulWidget {
  const _SaveSheet({required this.hint, required this.summary});
  final String hint, summary;

  @override
  State<_SaveSheet> createState() => _SaveSheetState();
}

class _SaveSheetState extends State<_SaveSheet> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        _labelled(t, 'Name', UtField(controller: _name, hint: widget.hint)),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: t.s2,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            widget.summary,
            style: ts(13, 400, color: t.tx2, height: 1.45),
          ),
        ),
        PillButton('Save', onTap: () => Navigator.of(context).pop(_name.text)),
      ],
    );
  }
}

Future<(String, String)?> _showStationSheet(BuildContext context) =>
    showUtSheet<(String, String)>(
      context,
      title: 'Add a station',
      builder: (_) => const _StationSheet(),
    );

class _StationSheet extends StatefulWidget {
  const _StationSheet();

  @override
  State<_StationSheet> createState() => _StationSheetState();
}

class _StationSheetState extends State<_StationSheet> {
  final _name = TextEditingController();
  final _url = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    super.dispose();
  }

  void _add() {
    final url = _url.text.trim();
    if (!(Uri.tryParse(url)?.hasScheme ?? false)) {
      toast('Enter a stream URL');
      return;
    }
    final name = _name.text.trim();
    Navigator.of(context).pop((name.isEmpty ? 'My station' : name, url));
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        _labelled(t, 'Name', UtField(controller: _name, hint: 'My station')),
        _labelled(
          t,
          'Stream URL',
          UtField(
            controller: _url,
            hint: 'https://stream.example.org/live.mp3',
            keyboard: TextInputType.url,
          ),
        ),
        Text(
          'Saved on your server as an internet radio station, so every Undertone app sees it.',
          style: ts(12, 400, color: t.tx3, height: 1.45),
        ),
        PillButton('Add station', onTap: _add),
      ],
    );
  }
}

Future<void> _showSmartSheet(BuildContext context) => showUtSheet<void>(
  context,
  title: 'New smart playlist',
  builder: (_) => const _SmartSheet(),
);

class _SmartSheet extends StatefulWidget {
  const _SmartSheet();

  @override
  State<_SmartSheet> createState() => _SmartSheetState();
}

// UNWIRED: nothing creates a smart playlist; the sheet opens only from the
// smart playlists section, behind `app.has('smartPlaylists')`.
class _SmartSheetState extends State<_SmartSheet> {
  final _name = TextEditingController();
  final _rules = {_smartRules.first};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        _labelled(
          t,
          'Name',
          UtField(controller: _name, hint: 'My smart playlist'),
        ),
        Text('Rules', style: ts(13, 600, color: t.tx2)),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final r in _smartRules)
              UtChip(
                r,
                on: _rules.contains(r),
                onTap: () => setState(
                  () => _rules.contains(r) ? _rules.remove(r) : _rules.add(r),
                ),
              ),
          ],
        ),
        PillButton(
          'Create',
          onTap: () {
            Navigator.of(context).pop();
            unwired('Smart playlists');
          },
        ),
      ],
    );
  }
}
