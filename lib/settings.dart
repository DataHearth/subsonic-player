import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'sheets.dart';
import 'theme.dart';
import 'widgets.dart';

const _appVersion = '0.1.0';

// UNWIRED: sample storage figures; real ones need an offline download store.
const _sampleStorage = (
  music: '12.4 GB',
  other: '84.2 GB',
  free: '31.4 GB',
  musicPct: 9.7,
  otherPct: 65.8,
);

// UNWIRED: sample downloads list; nothing is downloaded yet.
const _sampleDownloads = [
  ('Liked songs', 'Playlist · 8.2 GB'),
  ('Deep focus', 'Smart playlist · 3.1 GB'),
  ('Sample album', 'Album · 412 MB'),
];

const _qualities = [
  ('Original', 'Untouched file, lossless when the source is'),
  ('Opus 320', 'Transcoded by your server'),
  ('Opus 192', 'Close to lossless for most ears'),
  ('Opus 128', 'Saves data'),
  ('MP3 320', 'For servers without Opus'),
];

const _engines = [
  (
    'On this device',
    'Private and works offline. Analyses audio while charging.',
  ),
  (
    'On your server',
    'A companion service next to your music server, shared by all your devices.',
  ),
  (
    'ListenBrainz',
    'Open, community-run recommendations. Your plays are sent to ListenBrainz.',
  ),
  ('Off', 'No recommendations: just your library.'),
];

const _themes = [('dark', 'Dark'), ('light', 'Light'), ('system', 'System')];

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = app.api;
    return _Page(
      title: 'Settings',
      children: (context) => [
        if (api != null)
          _Group('Servers', [
            _NavRow(
              'Active server',
              value: 'Active',
              sub: Uri.tryParse(api.base)?.host ?? api.base,
              server: true,
              onTap: () => push(context, const _SubScreen('server')),
            ),
            // UNWIRED: the app holds a single server; multi-server needs a store.
            _NavRow(
              'Add a server',
              sub: 'Navidrome, Gonic, Airsonic, LMS…',
              onTap: () => push(context, const _SubScreen('addServer')),
            ),
          ]),
        _Group('Profiles', [
          // UNWIRED: profiles are sample data; the value would be the profile name.
          _NavRow('Current profile', onTap: () => showProfilesSheet(context)),
        ]),
        _Group('Appearance', [
          _NavRow(
            'Theme',
            value: _themeLabel(),
            onTap: () => push(context, const _SubScreen('theme')),
          ),
          _Toggle('Colours from artwork', 'dynamic', fallback: true),
        ]),
        // UNWIRED: gapless and normalisation are stored but the player ignores
        // them; equalizer and sleep timer values are placeholders.
        _Group('Playback', [
          _Toggle('Gapless playback', 'gapless', fallback: true),
          _Toggle(
            'Volume normalisation',
            'normalize',
            fallback: true,
            sub: 'ReplayGain, album mode',
          ),
          _NavRow(
            'Equalizer',
            value: app.flag('eqOn', true) ? app.str('eqPreset', 'Flat') : 'Off',
            onTap: () => showEqSheet(context),
          ),
          _NavRow(
            'Sleep timer',
            value: 'Off',
            onTap: () => showSleepSheet(context),
          ),
        ]),
        _Group('Audio quality', [
          _NavRow(
            'Streaming on Wi-Fi',
            value: app.str('quality.wifi', 'Original'),
            onTap: () => push(context, const _SubScreen('q-wifi')),
          ),
          // UNWIRED: mobile-data and download qualities are stored, not read.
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
        // UNWIRED: offline downloads do not exist yet; only the cache row is real.
        _Group('Offline', [
          _NavRow(
            'Cache',
            value: app.cacheLimit,
            onTap: () => push(context, const _SubScreen('cache')),
          ),
          _NavRow(
            'Downloaded music',
            value: _sampleStorage.music,
            onTap: () => push(context, const _SubScreen('downloads')),
          ),
          _Toggle('Download on mobile data', 'cellDl'),
        ]),
        // UNWIRED: the whole group is stored, no recommendation engine reads it.
        _Group('Recommendations', [
          _NavRow(
            'Engine',
            value: app.str('engine', 'Not set'),
            sub: 'On this device, on your server, or ListenBrainz',
            onTap: () => push(context, const _SubScreen('engine')),
          ),
          _Toggle('Learn from what I play', 'learnPlays', fallback: true),
          _Toggle('Learn from tracks I skip', 'learnSkips', fallback: true),
          _Toggle('Use my favourites and ratings', 'learnFav', fallback: true),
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
      ],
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
    return switch (id) {
      'server' => _Page(
        title: 'Server',
        children: (context) => [
          _Section(null, [
            _Info('Address', api?.base ?? ''),
            _Info('Username', api?.user ?? ''),
          ]),
          // UNWIRED: stored only; nothing rescans or changes TLS handling.
          _Group(null, [
            _Toggle(
              'Scan the library when the app opens',
              'scanOnOpen',
              fallback: true,
            ),
            _Toggle('Trust a self-signed certificate', 'selfSigned'),
          ]),
          _Actions([
            // UNWIRED: no ping call wired here.
            _Btn(
              'Test connection',
              _BtnKind.secondary,
              () => unwired('Test connection'),
            ),
            _Btn('Sign out', _BtnKind.danger, () {
              Navigator.of(context).popUntil((r) => r.isFirst);
              app.signOut();
            }),
          ]),
        ],
      ),
      'addServer' => _Page(
        title: 'Add a server',
        children: (context) => [
          const _Intro(
            'Any Subsonic or OpenSubsonic server works: Navidrome, Gonic, Airsonic-Advanced, LMS, Ampache…',
          ),
          // UNWIRED: the app holds a single server; adding another needs a store.
          const _Fields(),
          _Group(null, [
            _Toggle(
              'Use legacy authentication',
              'legacyAuth',
              sub: 'Only for old servers without token auth',
            ),
            _Toggle('Trust a self-signed certificate', 'newSelfSigned'),
          ]),
          _Actions([
            _Btn('Connect', _BtnKind.primary, () => unwired('Add a server')),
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
            for (final (title, size) in _sampleDownloads)
              _Download(title, size),
          ]),
          _Section('Storage limit', [
            for (final v in const ['16 GB', '32 GB', '64 GB', 'No limit'])
              _Radio(
                v,
                on: app.str('dlLimit', '32 GB') == v,
                onTap: () => app.setStr('dlLimit', v),
              ),
          ]),
          _Actions([
            _Btn(
              'Remove all downloads',
              _BtnKind.danger,
              () => unwired('Remove all downloads'),
            ),
          ]),
        ],
      ),
      'engine' => _Page(
        title: 'Recommendations',
        children: (context) => [
          const _Intro(
            'Choose where your taste profile is built. You can switch at any time; your history stays.',
          ),
          _Section('Engine', [
            for (final (v, sub) in _engines)
              _Radio(
                v,
                sub: sub,
                on: app.str('engine', 'Not set') == v,
                onTap: () => app.setStr('engine', v),
              ),
          ]),
        ],
      ),
      'history' => _Page(
        title: 'Listening history',
        children: (context) => [
          // UNWIRED: counts are sample data; there is no local play history.
          _Section(null, [
            _Info('Plays recorded', '18,204'),
            _Info('Since', 'March 2024'),
          ]),
          _Group(null, [
            _Toggle(
              'Send plays to ListenBrainz',
              'scrobble',
              sub: 'Scrobbling, like Last.fm',
            ),
          ]),
          _Actions([
            _Btn(
              'Export as JSON',
              _BtnKind.secondary,
              () => unwired('Export listening history'),
            ),
            _Btn(
              'Import from Last.fm or ListenBrainz',
              _BtnKind.secondary,
              () => unwired('Import listening history'),
            ),
            _Btn(
              'Clear history',
              _BtnKind.danger,
              () => unwired('Clear listening history'),
            ),
          ]),
          const _Note(
            'Clearing history resets recommendations for this profile only.',
          ),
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

class _Fields extends StatelessWidget {
  const _Fields();

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    Widget field(
      String label,
      String hint,
      TextInputType kb, {
      bool obscure = false,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: ts(13, 600, color: t.tx2)),
        const SizedBox(height: 8),
        UtField(hint: hint, keyboard: kb, obscure: obscure),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          field(
            'Server address',
            'https://music.example.org',
            TextInputType.url,
          ),
          const SizedBox(height: 14),
          field('Username', 'username', TextInputType.text),
          const SizedBox(height: 14),
          field(
            'Password or API key',
            '••••••••',
            TextInputType.text,
            obscure: true,
          ),
        ],
      ),
    );
  }
}

class _Storage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    Widget key(Color c, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(text, style: ts(12, 400, color: t.tx2)),
      ],
    );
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
              child: Row(
                children: [
                  Expanded(
                    flex: (_sampleStorage.musicPct * 10).round(),
                    child: ColoredBox(color: t.ac),
                  ),
                  Expanded(
                    flex: (_sampleStorage.otherPct * 10).round(),
                    child: ColoredBox(color: t.tx3),
                  ),
                  Expanded(
                    flex:
                        1000 -
                        (_sampleStorage.musicPct * 10).round() -
                        (_sampleStorage.otherPct * 10).round(),
                    child: const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              key(t.ac, 'Undertone · ${_sampleStorage.music}'),
              key(t.tx3, 'Other apps · ${_sampleStorage.other}'),
              Text(
                'Free · ${_sampleStorage.free}',
                style: ts(12, 400, color: t.tx2),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Download extends StatelessWidget {
  const _Download(this.title, this.size);
  final String title, size;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return _RowShell(
      onTap: null,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: t.s3,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(Icons.library_music_outlined, size: 20, color: t.tx2),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(15, 500, color: t.tx),
                ),
                const SizedBox(height: 2),
                Text(size, style: ts(12, 400, color: t.tx3)),
              ],
            ),
          ),
          IconTap(
            Icons.close_rounded,
            label: 'Remove download of $title',
            color: t.tx2,
            size: 18,
            onTap: () => unwired('Remove download'),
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
