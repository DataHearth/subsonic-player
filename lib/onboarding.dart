import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'theme.dart';
import 'widgets.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  // Debug builds prefill from `--dart-define-from-file=.env` (see `task run`).
  final _url = TextEditingController(
    text: kDebugMode ? const String.fromEnvironment('SUBSONIC_URL') : '',
  );
  final _user = TextEditingController(
    text: kDebugMode ? const String.fromEnvironment('SUBSONIC_USER') : '',
  );
  final _secret = TextEditingController(
    text: kDebugMode ? const String.fromEnvironment('SUBSONIC_PASSWORD') : '',
  );
  bool _advanced = false, _legacy = false, _selfSigned = false;
  bool _connecting = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _user.dispose();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_connecting) return;
    setState(() {
      _connecting = true;
      _error = null;
    });
    final error = await app.connect(
      _url.text,
      _user.text,
      _secret.text,
      legacy: _legacy,
    );
    if (mounted) {
      setState(() {
        _connecting = false;
        _error = error;
      });
    }
  }

  Widget _field(UT t, String label, Widget field) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: ts(13, 600, color: t.tx2)),
      const SizedBox(height: 8),
      field,
    ],
  );

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight - 56),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 24),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: t.ac,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Center(
                          child: UtGlyph.logo(size: 32, color: t.onAc),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Undertone',
                      style: ts(
                        40,
                        800,
                        display: true,
                        height: 1,
                        spacing: -1,
                        color: t.tx,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Your own music server, with a player that learns what you like.',
                      style: ts(17, 400, height: 1.45, color: t.tx2),
                    ),
                    const SizedBox(height: 28),
                    _field(
                      t,
                      'Server address',
                      UtField(
                        controller: _url,
                        hint: 'https://music.example.org',
                        keyboard: TextInputType.url,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _field(
                      t,
                      'Username',
                      UtField(controller: _user, hint: 'antoine'),
                    ),
                    const SizedBox(height: 16),
                    _field(
                      t,
                      'Password or API key',
                      UtField(
                        controller: _secret,
                        hint: '••••••••',
                        obscure: true,
                        onSubmitted: (_) => _connect(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Tap(
                        onTap: () => setState(() => _advanced = !_advanced),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 44),
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Advanced: legacy auth, self-signed certificates',
                            style: ts(14, 600, color: t.acTx),
                          ),
                        ),
                      ),
                    ),
                    if (_advanced)
                      Container(
                        margin: const EdgeInsets.only(top: 16),
                        decoration: BoxDecoration(
                          color: t.s1,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            SwitchRow(
                              'Legacy authentication',
                              sub: 'Sends the password itself; for old servers only',
                              on: _legacy,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              onTap: () => setState(() => _legacy = !_legacy),
                            ),
                            SwitchRow(
                              'Allow self-signed certificate',
                              on: _selfSigned,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              // UNWIRED: needs a certificate override on the
                              // HTTP client and on the audio player; the web
                              // build can never do it.
                              onTap: () {
                                setState(() => _selfSigned = !_selfSigned);
                                unwired('self-signed certificates');
                              },
                            ),
                          ],
                        ),
                      ),
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        _error!,
                        style: ts(14, 500, height: 1.4, color: t.acTx),
                      ),
                    ],
                    const Spacer(),
                    const SizedBox(height: 28),
                    Tap(
                      onTap: _connect,
                      child: Container(
                        height: 56,
                        decoration: BoxDecoration(
                          color: t.ac,
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (_connecting) ...[
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: t.onAc,
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Text(
                              _connecting ? 'Connecting…' : 'Connect',
                              style: ts(16, 700, color: t.onAc),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      // UNWIRED: one server at a time; "add more servers" is
                      // the canvas' wording, Settings has no multi-server yet.
                      'Works with Navidrome, Gonic, Airsonic-Advanced, LMS and any OpenSubsonic server. Add more servers later in Settings.',
                      textAlign: TextAlign.center,
                      style: ts(13, 400, height: 1.45, color: t.tx3),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
