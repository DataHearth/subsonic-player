import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'offline.dart';
import 'sheets.dart';
import 'subsonic.dart';
import 'theme.dart';
import 'widgets.dart';

const _appVersion = '0.1.0';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String _host(Subsonic s) => Uri.tryParse(s.base)?.host ?? s.base;

const _qualities = [
  ('Original', 'Untouched file, lossless when the source is'),
  ('Opus 320', 'Transcoded by your server'),
  ('Opus 192', 'Close to lossless for most ears'),
  ('Opus 128', 'Saves data'),
  ('MP3 320', 'For servers without Opus'),
];

const _themes = [('dark', 'Dark'), ('light', 'Light'), ('system', 'System')];

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = app.api;
    return _Page(
      title: 'Settings',
      children: (context) {
        // Read at each rebuild: a switch shows and flips what the engine
        // answered last, not what it was when the screen opened.
        final engine = app.engine;
        // Not app.has: the group stays when recommendations are off, so
        // they can be turned back on.
        final prefs = engine != null && engine.features.contains('preferences')
            ? engine.prefs
            : null;
        return [
          if (api != null)
            _Group('Servers', [
              for (final s in app.servers)
                _NavRow(
                  _host(s),
                  value: s == api ? 'Active' : null,
                  sub: s.user.isEmpty ? 'API key' : s.user,
                  server: true,
                  onTap: s == api
                      ? () => push(context, const _SubScreen('server'))
                      : () {
                          app.switchServer(s);
                          toast('Now on ${_host(s)}');
                        },
                ),
              _NavRow(
                'Add a server',
                sub: 'Undertone engine, Navidrome, Gonic, Airsonic, LMS…',
                onTap: () => push(context, const _AddServer()),
              ),
            ]),
          if (app.has('profiles'))
            _Group('Profiles', [
              // UNWIRED: profiles are sample data; the value would be the
              // profile name.
              _NavRow(
                'Current profile',
                onTap: () => showProfilesSheet(context),
              ),
            ]),
          _Group('Appearance', [
            _NavRow(
              'Theme',
              value: _themeLabel(),
              onTap: () => push(context, const _SubScreen('theme')),
            ),
            _Toggle('Colours from artwork', 'dynamic', fallback: true),
          ]),
          _Group('Playback', [
            _Toggle(
              'Volume normalisation',
              'normalize',
              fallback: true,
              sub: 'ReplayGain, album mode',
            ),
            _NavRow(
              'Equalizer',
              value: !AppState.hasEq
                  ? 'Android only'
                  : app.flag('eqOn', true)
                  ? app.str('eqPreset', 'Flat')
                  : 'Off',
              onTap: () => showEqSheet(context),
            ),
            _NavRow(
              'Sleep timer',
              value: app.sleepLabel,
              onTap: () => showSleepSheet(context),
            ),
          ]),
          _Group('Audio quality', [
            _NavRow(
              'Streaming on Wi-Fi',
              value: app.str('quality.wifi', 'Original'),
              onTap: () => push(context, const _SubScreen('q-wifi')),
            ),
            _NavRow(
              'Streaming on mobile data',
              value: app.str('quality.cell', 'Opus 192'),
              onTap: () => push(context, const _SubScreen('q-cell')),
            ),
            _NavRow(
              'Downloads',
              value: app.str('quality.dl', 'Original'),
              onTap: () => push(context, const _SubScreen('q-dl')),
            ),
          ]),
          _Group('Offline', [
            _NavRow(
              'Cache',
              value: app.cacheLimit,
              onTap: () => push(context, const _SubScreen('cache')),
            ),
            _NavRow(
              'Downloaded music',
              value: bytesLabel(app.downloadedBytes),
              onTap: () => push(context, const _SubScreen('downloads')),
            ),
            _Toggle('Download on mobile data', 'cellDl'),
          ]),
          // The history is this device's, so it stays without an engine.
          _Group(prefs != null ? 'Recommendations' : 'History', [
            if (prefs != null) ...[
              SwitchRow(
                'Recommendations',
                on: prefs.enabled,
                onTap: () => app.setEnginePref(enabled: !prefs.enabled),
              ),
              SwitchRow(
                'Learn from what I play',
                on: prefs.learnPlays,
                onTap: () => app.setEnginePref(learnPlays: !prefs.learnPlays),
              ),
              SwitchRow(
                'Learn from tracks I skip',
                on: prefs.learnSkips,
                onTap: () => app.setEnginePref(learnSkips: !prefs.learnSkips),
              ),
              SwitchRow(
                'Use my favourites and ratings',
                on: prefs.learnFavourites,
                onTap: () =>
                    app.setEnginePref(learnFavourites: !prefs.learnFavourites),
              ),
            ],
            if (app.has('outside'))
              _Toggle(
                'Suggest music outside my library',
                'outside',
                fallback: true,
                sub: 'Shows previews and a wishlist',
              ),
            _NavRow(
              'Listening history',
              value: 'Export or clear',
              onTap: () => push(context, const _SubScreen('history')),
            ),
          ]),
          // UNWIRED: remote control of this device is stored, nothing listens.
          if (app.has('devices'))
            _Group('Devices', [
              _NavRow(
                'Cast and connected devices',
                value: 'This phone',
                onTap: () => showDevicesSheet(context),
              ),
              _Toggle(
                'Let my other devices control this one',
                'remote',
                fallback: true,
              ),
            ]),
          _Group('About', [
            _NavRow(
              'Undertone',
              value: 'Version $_appVersion',
              onTap: () => push(context, const _SubScreen('about')),
            ),
          ]),
        ];
      },
    );
  }
}

String _themeLabel() {
  final cur = app.str('theme', 'system');
  return _themes.firstWhere((e) => e.$1 == cur, orElse: () => _themes.first).$2;
}

class _SubScreen extends StatelessWidget {
  const _SubScreen(this.id);
  final String id;

  @override
  Widget build(BuildContext context) {
    final api = app.api;
    final host = api == null ? '' : _host(api);
    final since = app.playsSince;
    return switch (id) {
      'server' => _Page(
        title: 'Server',
        children: (context) => [
          _Section(null, [
            _Info('Address', api?.base ?? ''),
            _Info('Username', api?.user ?? ''),
          ]),
          _Group(null, [
            _Toggle('Scan the library when the app opens', 'scanOnOpen'),
            SwitchRow(
              'Trust a self-signed certificate',
              on: app.trusts(host),
              onTap: () => app.setTrust(host, !app.trusts(host)),
            ),
          ]),
          _Actions([
            _Btn('Test connection', _BtnKind.secondary, () async {
              final watch = Stopwatch()..start();
              try {
                await api?.ping();
                toast('Connected · ${watch.elapsedMilliseconds} ms');
              } on SubsonicError catch (e) {
                toast(e.message);
              }
            }),
            _Btn('Remove server', _BtnKind.danger, () {
              Navigator.of(context).popUntil((r) => r.isFirst);
              app.signOut();
              toast('Server removed');
            }),
          ]),
        ],
      ),
      'theme' => _Page(
        title: 'Theme',
        children: (context) => [
          _Section('Theme', [
            for (final (v, label) in _themes)
              _Radio(
                label,
                on: app.str('theme', 'system') == v,
                onTap: () => app.setStr('theme', v),
              ),
          ]),
        ],
      ),
      'q-wifi' => _quality('Streaming on Wi-Fi', 'wifi', 'Original'),
      'q-cell' => _quality(
        'Mobile data',
        'cell',
        'Opus 192',
        note: 'Opus 192 uses about 85 MB per hour.',
      ),
      'q-dl' => _quality('Download quality', 'dl', 'Original'),
      'cache' => _Page(
        title: 'Cache',
        children: (context) => [
          const _Intro(
            'Music and artwork you play are kept on this device, so they load without the network next time. The oldest go first when the limit is reached.',
          ),
          _Section('Music cache limit', [
            for (final v in AppState.cacheLimits.keys)
              _Radio(
                v,
                on: app.cacheLimit == v,
                onTap: () {
                  app.setStr('cacheLimit', v);
                  app.trimCaches();
                },
              ),
          ]),
          _Actions([
            _Btn('Clear cache', _BtnKind.danger, () async {
              final freed = await app.trimCaches(purge: true);
              toast('Cleared ${(freed / 1048576).round()} MB');
            }),
          ]),
        ],
      ),
      'downloads' => _Page(
        title: 'Downloaded music',
        children: (context) => [
          _Storage(),
          _Section('Downloads', [
            if (app.packs.isEmpty) const _Note('Nothing downloaded yet.'),
            for (final p in app.packs) _Download(p),
          ]),
          _Section('Storage limit', [
            for (final v in Offline.downloadLimits.keys)
              _Radio(
                v,
                on: app.str('dlLimit', '32 GB') == v,
                onTap: () => app.setStr('dlLimit', v),
              ),
          ]),
          _Actions([
            _Btn('Remove all downloads', _BtnKind.danger, () {
              app.removeAllDownloads();
              toast('All downloads removed');
            }),
          ]),
        ],
      ),
      'history' => _Page(
        title: 'Listening history',
        children: (context) => [
          _Section(null, [
            _Info('Plays recorded', '${app.plays}'),
            _Info(
              'Since',
              since == null ? '–' : '${_months[since.month - 1]} ${since.year}',
            ),
          ]),
          _Group(null, [
            _Toggle(
              'Send plays to ListenBrainz',
              'scrobble',
              sub: 'Scrobbling, like Last.fm',
            ),
          ]),
          _Actions([
            _Btn('Export as JSON', _BtnKind.secondary, () async {
              try {
                toast('Saved ${await app.exportHistory()}');
              } on Object catch (e) {
                toast('Export failed: $e');
              }
            }),
            // UNWIRED: an import needs the Last.fm or ListenBrainz API.
            if (app.has('historyImport'))
              _Btn(
                'Import from Last.fm or ListenBrainz',
                _BtnKind.secondary,
                () => unwired('Import listening history'),
              ),
            _Btn('Clear history', _BtnKind.danger, () {
              app.clearHistory();
              toast('History cleared');
            }),
          ]),
          const _Note('Plays are recorded on this device, for every server.'),
        ],
      ),
      'about' => _Page(
        title: 'About',
        children: (context) => [
          _Section(null, [
            _Info('Version', _appVersion),
            _Info('Server API', 'Subsonic 1.16.1 + OpenSubsonic'),
          ]),
          _Actions([
            _Btn(
              'Open-source licences',
              _BtnKind.secondary,
              () => showLicensePage(
                context: context,
                applicationName: 'Undertone',
                applicationVersion: _appVersion,
              ),
            ),
          ]),
          const _Note(
            'Artwork and previews from Deezer. Metadata from MusicBrainz. Synced lyrics from LRCLIB.',
          ),
        ],
      ),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _quality(String title, String key, String fallback, {String? note}) =>
      _Page(
        title: title,
        children: (context) => [
          _Section('Quality', [
            for (final (v, sub) in _qualities)
              _Radio(
                v,
                sub: sub,
                on: app.str('quality.$key', fallback) == v,
                onTap: () => app.setStr('quality.$key', v),
              ),
          ]),
          if (note != null) _Note(note),
        ],
      );
}

class _Page extends StatelessWidget {
  const _Page({required this.title, required this.children});
  final String title;
  final List<Widget> Function(BuildContext) children;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          SizedBox(
            height: 48,
            child: Row(
              children: [
                const SizedBox(width: 8),
                if (Navigator.of(context).canPop())
                  IconTap(
                    Icons.arrow_back_rounded,
                    label: 'Back',
                    color: t.tx,
                    onTap: () => Navigator.of(context).maybePop(),
                  )
                else
                  const SizedBox(width: 44),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: hTitle(t),
                  ),
                ),
              ],
            ),
          ),
          for (final c in children(context)) ...[const SizedBox(height: 20), c],
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
    child: Text(
      text.toUpperCase(),
      style: ts(12, 700, color: UT.of(context).tx3, spacing: 0.8),
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group(this.title, this.rows);
  final String? title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [if (title != null) _Heading(title!), ...rows],
  );
}

class _Section extends _Group {
  const _Section(super.title, super.rows);
}

class _Toggle extends StatelessWidget {
  const _Toggle(this.label, this.keyName, {this.sub, this.fallback = false});
  final String label, keyName;
  final String? sub;
  final bool fallback;

  @override
  Widget build(BuildContext context) {
    final on = app.flag(keyName, fallback);
    return SwitchRow(
      label,
      sub: sub,
      on: on,
      onTap: () => app.setFlag(keyName, !on),
    );
  }
}

class _RowShell extends StatelessWidget {
  const _RowShell({required this.onTap, required this.child});
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: child,
    ),
  );
}

class _Labels extends StatelessWidget {
  const _Labels(this.label, this.sub);
  final String label;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: ts(15, 500, color: t.tx)),
        if (sub != null) ...[
          const SizedBox(height: 2),
          Text(sub!, style: ts(12, 400, color: t.tx3, height: 1.4)),
        ],
      ],
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow(
    this.label, {
    this.value,
    this.sub,
    this.server = false,
    required this.onTap,
  });
  final String label;
  final String? value, sub;
  final bool server;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return _RowShell(
      onTap: onTap,
      child: Row(
        children: [
          if (server) ...[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: t.acSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.dns_outlined, size: 20, color: t.acTx),
            ),
            const SizedBox(width: 16),
          ],
          Expanded(child: _Labels(label, sub)),
          if (value != null && value!.isNotEmpty) ...[
            const SizedBox(width: 16),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                value!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ts(14, 400, color: t.tx2),
              ),
            ),
          ],
          const SizedBox(width: 16),
          Icon(Icons.chevron_right_rounded, size: 16, color: t.tx3),
        ],
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return _RowShell(
      onTap: null,
      child: Row(
        children: [
          Text(label, style: ts(15, 400, color: t.tx)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: ts(14, 400, color: t.tx2),
            ),
          ),
        ],
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio(this.label, {this.sub, required this.on, required this.onTap});
  final String label;
  final String? sub;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    const d = Duration(milliseconds: 200);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      child: _RowShell(
        onTap: onTap,
        child: Row(
          children: [
            AnimatedContainer(
              duration: d,
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: on ? t.ac : t.tx3, width: 2),
              ),
              child: AnimatedScale(
                duration: d,
                scale: on ? 1 : 0,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: t.ac,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(child: _Labels(label, sub)),
          ],
        ),
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Text(
      text,
      style: ts(14, 400, color: UT.of(context).tx2, height: 1.45),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Text(
      text,
      style: ts(12, 400, color: UT.of(context).tx3, height: 1.45),
    ),
  );
}

class _AddServer extends StatefulWidget {
  const _AddServer();

  @override
  State<_AddServer> createState() => _AddServerState();
}

class _AddServerState extends State<_AddServer> {
  final _url = TextEditingController();
  final _user = TextEditingController();
  final _secret = TextEditingController();
  var _legacy = false, _selfSigned = false, _busy = false;

  @override
  void dispose() {
    _url.dispose();
    _user.dispose();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_busy) return;
    setState(() => _busy = true);
    final error = await app.connect(
      _url.text,
      _user.text,
      _secret.text,
      legacy: _legacy,
      selfSigned: _selfSigned,
    );
    // On success the tabs start over on the new server and this screen with
    // them.
    toast(error ?? 'Server added');
    if (mounted) setState(() => _busy = false);
  }

  Widget _field(
    UT t,
    String label,
    String hint,
    TextEditingController controller, {
    TextInputType keyboard = TextInputType.text,
    bool obscure = false,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: ts(13, 600, color: t.tx2)),
      const SizedBox(height: 8),
      UtField(
        controller: controller,
        hint: hint,
        keyboard: keyboard,
        obscure: obscure,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return _Page(
      title: 'Add a server',
      children: (context) => [
        const _Intro(
          'An Undertone engine or any Subsonic or OpenSubsonic server works: Navidrome, Gonic, Airsonic-Advanced, LMS, Ampache…',
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            children: [
              _field(
                t,
                'Server address',
                'https://music.example.org',
                _url,
                keyboard: TextInputType.url,
              ),
              const SizedBox(height: 14),
              _field(t, 'Username', 'username', _user),
              const SizedBox(height: 14),
              _field(
                t,
                'Password or API key',
                '••••••••',
                _secret,
                obscure: true,
              ),
            ],
          ),
        ),
        _Group(null, [
          SwitchRow(
            'Use legacy authentication',
            sub: 'Only for old servers without token auth',
            on: _legacy,
            onTap: () => setState(() => _legacy = !_legacy),
          ),
          SwitchRow(
            'Trust a self-signed certificate',
            on: _selfSigned,
            onTap: () => setState(() => _selfSigned = !_selfSigned),
          ),
        ]),
        _Actions([
          _Btn(_busy ? 'Connecting…' : 'Connect', _BtnKind.primary, _connect),
        ]),
      ],
    );
  }
}

class _Storage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final used = app.downloadedBytes;
    final limit = app.str('dlLimit', '32 GB');
    final gb = Offline.downloadLimits[limit] ?? 0;
    // ponytail: the bar is the downloads against their limit. The canvas'
    // "Other apps" and "Free" need the disk's own figures, which only a
    // plugin can read.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Container(
              height: 12,
              color: t.s3,
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: gb == 0
                    ? 0
                    : (used / (gb * 1024 * 1024 * 1024)).clamp(0.0, 1.0),
                child: ColoredBox(color: t.ac, child: const SizedBox.expand()),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: t.ac,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Undertone · ${bytesLabel(used)}',
                    style: ts(12, 400, color: t.tx2),
                  ),
                ],
              ),
              Text('Limit · $limit', style: ts(12, 400, color: t.tx2)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Download extends StatelessWidget {
  const _Download(this.pack);
  final Pack pack;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final size = bytesLabel(app.packBytes(pack));
    return _RowShell(
      onTap: null,
      child: Row(
        children: [
          if (pack.key == 'liked')
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: t.ac,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(Icons.favorite_rounded, size: 20, color: t.onAc),
            )
          else
            Cover(
              pack.coverArt,
              size: 44,
              radius: 6,
              icon: Icons.library_music_outlined,
            ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pack.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(15, 500, color: t.tx),
                ),
                const SizedBox(height: 2),
                Text(
                  app.downloading.contains(pack.key)
                      ? '${pack.kind} · downloading, $size so far'
                      : '${pack.kind} · $size',
                  style: ts(12, 400, color: t.tx3),
                ),
              ],
            ),
          ),
          IconTap(
            Icons.close_rounded,
            label: 'Remove download of ${pack.title}',
            color: t.tx2,
            size: 18,
            onTap: () => app.removeDownload(pack.key),
          ),
        ],
      ),
    );
  }
}

enum _BtnKind { primary, secondary, danger }

class _Btn extends StatelessWidget {
  const _Btn(this.label, this.kind, this.onTap);
  final String label;
  final _BtnKind kind;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final danger = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFFF7B72)
        : const Color(0xFFB42318);
    final (bg, fg) = switch (kind) {
      _BtnKind.primary => (t.ac, t.onAc),
      _BtnKind.secondary => (t.s2, t.tx),
      _BtnKind.danger => (Colors.transparent, danger),
    };
    return Tap(
      onTap: onTap,
      child: Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(24),
          border: kind == _BtnKind.danger ? Border.all(color: danger) : null,
        ),
        child: Text(label, style: ts(15, 700, color: fg)),
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions(this.buttons);
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Column(
      children: [
        for (var i = 0; i < buttons.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          buttons[i],
        ],
      ],
    ),
  );
}
