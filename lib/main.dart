import 'package:flutter/foundation.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'home.dart';
import 'library.dart';
import 'now_playing.dart';
import 'onboarding.dart';
import 'radio.dart';
import 'search.dart';
import 'sheets.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The media session: controls in the notification, on the lock screen and
  // on a headset, and playback kept alive in the background. Its plugin
  // exists on Android only among the platforms built here.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'io.github.datahearth.undertone.playback',
      androidNotificationChannelName: 'Playback',
      androidNotificationOngoing: true,
    );
  }
  await app.init();
  runApp(const UndertoneApp());
}

class UndertoneApp extends StatelessWidget {
  const UndertoneApp({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => MaterialApp(
      title: 'Undertone',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: messengerKey,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: app.themeMode,
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        overscroll: false,
      ),
      // ponytail: the canvas only designs a phone, so wide windows (desktop,
      // web) get a centred phone-width column; a real wide layout replaces
      // this when one is designed.
      builder: (context, child) => ColoredBox(
        color: Colors.black,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            // A page that draws under the status bar may set its own.
            child: AnnotatedRegion(
              value: statusBar(onDark: UT.of(context).dark),
              child: child!,
            ),
          ),
        ),
      ),
      home: app.api == null
          ? const OnboardingScreen()
          : Shell(key: ValueKey(app.api!.id)),
    ),
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  static const _screens = <Widget>[
    Pull(child: HomeScreen()),
    Pull(child: SearchScreen()),
    Pull(child: LibraryScreen()),
    Pull(child: RadioScreen()),
  ];

  /// Tabs are built on first visit, so a cold start loads Home only.
  final _visited = <int>{};

  void _select(int i) {
    if (tab.value == i) {
      tabNavs[i].currentState?.popUntil((r) => r.isFirst);
    } else {
      tab.value = i;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return ValueListenableBuilder(
      valueListenable: tab,
      builder: (context, current, _) {
        _visited.add(current);
        final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
        return Scaffold(
          backgroundColor: t.bg,
          // Each page keeps clear of the status bar itself, see [push].
          body: SafeArea(
            top: false,
            bottom: false,
            child: Column(
              children: [
                Expanded(
                  child: IndexedStack(
                    index: current,
                    children: [
                      for (var i = 0; i < 4; i++)
                        if (_visited.contains(i))
                          NavigatorPopHandler(
                            onPopWithResult: (_) =>
                                tabNavs[i].currentState?.maybePop(),
                            child: Navigator(
                              key: tabNavs[i],
                              // The route is made once: its colour is read
                              // from its own context so that it follows a
                              // theme change.
                              onGenerateRoute: (_) => MaterialPageRoute<void>(
                                builder: (context) => ColoredBox(
                                  color: UT.of(context).bg,
                                  child: SafeArea(
                                    bottom: false,
                                    child: _screens[i],
                                  ),
                                ),
                              ),
                            ),
                          )
                        else
                          const SizedBox(),
                    ],
                  ),
                ),
                // Above the keyboard these two would leave the list a sliver.
                if (!typing) ...[
                  const MiniPlayer(),
                  _NavBar(current: current, onSelect: _select),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.current, required this.onSelect});
  final int current;
  final ValueChanged<int> onSelect;

  static const _tabs = [
    ('Home', Icons.home_outlined, Icons.home_rounded),
    ('Search', Icons.search_rounded, Icons.search_rounded),
    ('Library', Icons.library_music_outlined, Icons.library_music_rounded),
    ('Radio', Icons.sensors_rounded, Icons.sensors_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Container(
      color: t.s1,
      padding: EdgeInsets.fromLTRB(
        8,
        12,
        8,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Row(
        children: [
          for (final (i, (label, icon, iconOn)) in _tabs.indexed)
            Expanded(
              child: Semantics(
                selected: i == current,
                child: Tap(
                  onTap: () => onSelect(i),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          height: 26,
                          child: label == 'Library'
                              ? UtGlyph.library(
                                  size: 24,
                                  color: i == current ? t.acTx : t.tx3,
                                  stroke: i == current ? 2.4 : 1.8,
                                )
                              : Icon(
                                  i == current ? iconOn : icon,
                                  size: 24,
                                  color: i == current ? t.acTx : t.tx3,
                                ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          label,
                          style: ts(
                            12,
                            i == current ? 700 : 500,
                            color: i == current ? t.acTx : t.tx3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The drag in progress on the mini player, if it is pulling the player up.
PullIn? _pull;

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        if (!app.hasMedia) return const SizedBox();
        final song = app.current;
        final live = app.live;
        final onAir = app.onAir;
        final tint = app.tint(t);
        final bg = app.dynamicColor && app.artColor != null ? tint.bg : t.s2;
        final total = Duration(seconds: song?.duration ?? 0);
        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: GestureDetector(
            onHorizontalDragEnd: skipOnSwipe,
            onVerticalDragStart: (_) => pushRoot(
              context,
              const NowPlayingScreen(),
              pullIn: _pull = PullIn(),
            ),
            onVerticalDragUpdate: (d) => _pull?.move(d.delta.dy),
            onVerticalDragEnd: (d) => _pull?.release(d.primaryVelocity ?? 0),
            onVerticalDragCancel: () => _pull?.release(0),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 500),
              height: 60,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Stack(
                // The row fills the bar, which centres what is in it.
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 8, right: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Tap(
                            onTap: () =>
                                pushRoot(context, const NowPlayingScreen()),
                            label: 'Open player',
                            child: Row(
                              children: [
                                Cover(
                                  live != null ? null : song?.coverArt,
                                  size: 44,
                                  icon: live != null
                                      ? Icons.sensors_rounded
                                      : Icons.music_note_rounded,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TwoLine(
                                    onAir?.title ?? live?.name ?? song!.title,
                                    onAir != null
                                        ? [
                                            ?onAir.artist,
                                            live!.name,
                                          ].join(' · ')
                                        : live != null
                                        ? 'Live radio'
                                        : [
                                            song!.artist,
                                            // UNWIRED: playback is always
                                            // local; the canvas shows the
                                            // active device here.
                                            if (app.has('devices'))
                                              'This phone',
                                          ].join(' · '),
                                    size: 14,
                                    weight: 700,
                                    color: tint.ink,
                                    subColor: tint.ink2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (app.has('devices'))
                          IconTap(
                            Icons.smartphone_rounded,
                            size: 22,
                            color: tint.ink,
                            label: 'Play on another device',
                            onTap: () => showDevicesSheet(context),
                          ),
                        IconTap(
                          app.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 28,
                          color: tint.ink,
                          label: app.playing ? 'Pause' : 'Play',
                          onTap: app.toggle,
                        ),
                      ],
                    ),
                  ),
                  if (live == null && total > Duration.zero)
                    Positioned(
                      left: 8,
                      right: 8,
                      bottom: 0,
                      height: 2,
                      child: StreamBuilder<Duration>(
                        stream: app.player.positionStream,
                        builder: (_, snap) => LinearProgressIndicator(
                          value:
                              ((snap.data ?? Duration.zero).inMilliseconds /
                                      total.inMilliseconds)
                                  .clamp(0.0, 1.0),
                          backgroundColor: tint.track,
                          color: tint.ink,
                        ),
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
}
