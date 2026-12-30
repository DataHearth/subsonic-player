import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'subsonic.dart';
import 'theme.dart';

/// A button with no Material ink, like the canvas' bare `<button>`s.
class Tap extends StatelessWidget {
  const Tap({super.key, required this.onTap, required this.child, this.label});
  final VoidCallback? onTap;
  final Widget child;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: child,
    ),
  );
}

/// A 44×44 icon button, the canvas' minimum touch target.
class IconTap extends StatelessWidget {
  const IconTap(
    this.icon, {
    super.key,
    required this.onTap,
    required this.label,
    this.color,
    this.size = 24,
    this.box = 44,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final String label;
  final Color? color;
  final double size, box;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    label: label,
    child: SizedBox(
      width: box,
      height: box,
      child: Icon(icon, size: size, color: color ?? UT.of(context).tx),
    ),
  );
}

/// The canvas' badge of a track the user has never played.
class NewBadge extends StatelessWidget {
  const NewBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: t.ac,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text('NEW', style: ts(10, 800, color: t.onAc, spacing: 0.5)),
    );
  }
}

/// A title over one line of detail, each cut with an ellipsis.
class TwoLine extends StatelessWidget {
  const TwoLine(
    this.title,
    this.sub, {
    super.key,
    this.size = 15,
    this.weight = 600,
    this.gap = 2,
    this.color,
    this.subColor,
    this.downloaded = false,
    this.isNew = false,
  });
  final String title, sub;
  final double size, gap;
  final int weight;
  final Color? color, subColor;

  /// Leads the second line with the canvas' "Downloaded" badge.
  final bool downloaded;

  /// Follows the title with a [NewBadge].
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ts(size, weight, color: color ?? t.tx),
              ),
            ),
            if (isNew) ...[const SizedBox(width: 6), const NewBadge()],
          ],
        ),
        SizedBox(height: gap),
        Row(
          children: [
            if (downloaded) ...[
              Icon(
                Icons.download_for_offline_rounded,
                size: 14,
                color: t.acTx,
                semanticLabel: 'Downloaded',
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ts(12, 400, color: subColor ?? t.tx2),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A list row: [leading], a [TwoLine] label, then [trailing].
class MediaRow extends StatelessWidget {
  const MediaRow({
    super.key,
    required this.leading,
    required this.title,
    required this.sub,
    required this.onTap,
    this.trailing = const [],
    this.minHeight = 60,
    this.gap = 12,
    this.labelGap = 2,
    this.color,
    this.subColor,
    this.downloaded = false,
    this.isNew = false,
  });
  final bool downloaded, isNew;
  final Widget leading;
  final String title, sub;
  final VoidCallback? onTap;
  final List<Widget> trailing;
  final double minHeight, gap, labelGap;
  final Color? color, subColor;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Row(
        children: [
          leading,
          SizedBox(width: gap),
          Expanded(
            child: TwoLine(
              title,
              sub,
              gap: labelGap,
              color: color,
              subColor: subColor,
              downloaded: downloaded,
              isNew: isNew,
            ),
          ),
          ...trailing,
        ],
      ),
    ),
  );
}

/// A song in a list, led by its [number] or else its cover; the one being
/// played is in the accent colour with the equalizer bars.
class SongRow extends StatelessWidget {
  const SongRow(
    this.song, {
    super.key,
    required this.onTap,
    this.number,
    this.sub,
    this.onMore,
  });
  final Song song;
  final VoidCallback onTap;
  final int? number;

  /// The line under the title, the song's artist unless given.
  final String? sub;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final now = app.current?.id == song.id && app.live == null;
    final bars = EqBars(color: t.acTx, running: app.playing);
    return MediaRow(
      onTap: onTap,
      minHeight: number == null ? 60 : 56,
      gap: number == null ? 12 : 14,
      leading: number == null
          ? Cover(song.coverArt, size: 44, radius: 4)
          : SizedBox(
              width: 20,
              child: now
                  ? Align(alignment: Alignment.centerRight, child: bars)
                  : Text(
                      '$number',
                      textAlign: TextAlign.right,
                      style: ts(14, 400, color: t.tx3).copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
            ),
      title: song.title,
      sub: sub ?? song.artist,
      color: now ? t.acTx : null,
      trailing: [
        if (number != null)
          const SizedBox(width: 8)
        else if (now) ...[
          bars,
          const SizedBox(width: 12),
        ],
        Text(clockS(song.duration), style: ts(13, 400, color: t.tx3)),
        if (onMore != null)
          IconTap(
            Icons.more_vert_rounded,
            label: 'More options',
            size: 20,
            box: 40,
            color: t.tx3,
            onTap: onMore,
          ),
      ],
    );
  }
}

/// Cover art from the server, or a flat placeholder tile.
class Cover extends StatelessWidget {
  const Cover(
    this.artId, {
    super.key,
    this.size,
    this.radius = 4,
    this.icon = Icons.music_note_rounded,
  });
  final String? artId;

  /// Null fills the parent (use inside an AspectRatio or a sized box).
  final double? size;
  final double radius;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final placeholder = ColoredBox(
      color: t.s3,
      child: Center(
        child: Icon(icon, color: t.tx3, size: (size ?? 96) * 0.4),
      ),
    );
    final api = app.api;
    final px = ((size ?? 300) * MediaQuery.devicePixelRatioOf(context)).round();
    final fetch = px <= 160 ? 160 : (px <= 320 ? 320 : 640);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: artId == null || api == null
            ? placeholder
            : Image(
                image: app.cover(artId!, fetch),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => placeholder,
                frameBuilder: (_, child, frame, sync) =>
                    sync || frame != null ? child : placeholder,
              ),
      ),
    );
  }
}

/// The two patterns of the canvas' listening mixes (`patStyle()`).
enum MixPattern { repeat, forgotten }

/// How a mix or a tuned radio is drawn: a square of [bg] with [ink] on it,
/// and a number for a daily mix, a pattern for a listening mix or an icon
/// for a radio.
class MixLook {
  const MixLook.radio(this.bg, this.ink, IconData this.icon)
    : n = null,
      pattern = null;

  /// A daily mix has the canvas' four daily-mix colours, cycling, and the
  /// number in the engine's id (`daily-2`), which counts its mixes best
  /// first. A listening mix has the look of `on-repeat` or `forgotten`; one
  /// with another id takes either, always the same for that id.
  factory MixLook.of(ServerMix mix) {
    if (mix.kind == 'listening') {
      final repeat = switch (mix.id) {
        'on-repeat' => true,
        'forgotten' => false,
        final id => id.codeUnits.fold(0, (sum, c) => sum + c).isEven,
      };
      return repeat
          ? const MixLook._(
              Color(0xFF1F4E79),
              Color(0xFFFFFFFF),
              pattern: MixPattern.repeat,
            )
          : const MixLook._(
              Color(0xFF6B2D5C),
              Color(0xFFFFFFFF),
              pattern: MixPattern.forgotten,
            );
    }
    final n = int.tryParse(RegExp(r'\d+$').stringMatch(mix.id) ?? '') ?? 1;
    final (bg, ink) = _dailyColors[(n - 1) % _dailyColors.length];
    return MixLook._(bg, ink, n: '$n'.padLeft(2, '0'));
  }

  const MixLook._(this.bg, this.ink, {this.n, this.pattern}) : icon = null;

  static const _dailyColors = [
    (Color(0xFFD9573B), Color(0xFF1A0F0A)),
    (Color(0xFF3E6B5A), Color(0xFFFFFFFF)),
    (Color(0xFF5B3FA0), Color(0xFFFFFFFF)),
    (Color(0xFFA4672B), Color(0xFFFFFFFF)),
  ];

  final Color bg, ink;
  final String? n;
  final IconData? icon;
  final MixPattern? pattern;
  String get eyebrow => icon != null
      ? 'Radio'
      : pattern != null
      ? 'Your listening'
      : 'Daily mix';
}

/// The pattern of a listening mix behind [child], over the bottom [fill] of
/// the tile; nothing for the other looks. [unit] is the pitch of the stripes
/// or dots, which the canvas sets in proportion to the tile.
class MixBackdrop extends StatelessWidget {
  const MixBackdrop(
    this.look, {
    super.key,
    required this.unit,
    this.fill = 0.58,
    this.child,
  });
  final MixLook look;
  final double unit, fill;
  final Widget? child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: switch (look.pattern) {
      final p? => _MixPatternPainter(p, unit, fill),
      null => null,
    },
    child: child,
  );
}

class _MixPatternPainter extends CustomPainter {
  const _MixPatternPainter(this.pattern, this.unit, this.fill);
  final MixPattern pattern;
  final double unit, fill;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Rect.fromLTRB(
      0,
      size.height * (1 - fill),
      size.width,
      size.height,
    );
    canvas.clipRect(area);
    switch (pattern) {
      case MixPattern.repeat:
        final paint = Paint()..color = const Color(0xFFFF8A63);
        for (var y = area.top; y < area.bottom; y += unit) {
          canvas.drawRect(Rect.fromLTWH(0, y, size.width, unit * 0.4), paint);
        }
      case MixPattern.forgotten:
        const dot = Color(0xFFF2C14E);
        final r = unit * 0.22;
        final paint = Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            r,
            [dot, dot, dot.withAlpha(0)],
            [0, 0.16 / 0.22, 1],
          );
        canvas.saveLayer(area, Paint());
        for (var y = area.top + unit / 2; y - r < area.bottom; y += unit) {
          for (var x = unit / 2; x - r < area.right; x += unit) {
            canvas
              ..save()
              ..translate(x, y)
              ..drawCircle(Offset.zero, r, paint)
              ..restore();
          }
        }
        canvas
          ..drawRect(
            area,
            Paint()
              ..blendMode = BlendMode.dstIn
              ..shader = ui.Gradient.linear(
                area.topLeft,
                area.bottomLeft,
                const [Color(0x00000000), Color(0xFF000000)],
                [0, 0.85],
              ),
          )
          ..restore();
    }
  }

  @override
  bool shouldRepaint(_MixPatternPainter old) =>
      old.pattern != pattern || old.unit != unit || old.fill != fill;
}

/// Filter chip (`chip()` in the canvas).
class UtChip extends StatelessWidget {
  const UtChip(this.label, {super.key, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Tap(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? t.ac : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? t.ac : t.line),
        ),
        child: Text(label, style: ts(13, 600, color: on ? t.onAc : t.tx)),
      ),
    );
  }
}

/// Segmented button (`segBtn()` in the canvas); put several in a Row.
class SegBtn extends StatelessWidget {
  const SegBtn(this.label, {super.key, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Expanded(
      child: Tap(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? t.ac : t.s2,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(label, style: ts(13, 600, color: on ? t.onAc : t.tx)),
        ),
      ),
    );
  }
}

/// The canvas' Android switch: 52×32 track, thumb growing from 16 to 24.
class UtSwitch extends StatelessWidget {
  const UtSwitch(this.on, {super.key});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    const d = Duration(milliseconds: 200);
    return AnimatedContainer(
      duration: d,
      width: 52,
      height: 32,
      decoration: BoxDecoration(
        color: on ? t.ac : t.s2,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: on ? t.ac : t.tx3, width: 2),
      ),
      child: AnimatedAlign(
        duration: d,
        alignment: on ? Alignment.centerRight : Alignment.centerLeft,
        child: AnimatedContainer(
          duration: d,
          margin: EdgeInsets.symmetric(horizontal: on ? 2 : 4),
          width: on ? 24 : 16,
          height: on ? 24 : 16,
          decoration: BoxDecoration(
            color: on ? t.onAc : t.tx3,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

/// A row with a label, an optional sub-label and a [UtSwitch].
class SwitchRow extends StatelessWidget {
  const SwitchRow(
    this.label, {
    super.key,
    this.sub,
    required this.on,
    required this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
  });
  final String label;
  final String? sub;
  final bool on;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Semantics(
      toggled: on,
      child: Tap(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: padding,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: ts(15, 500, color: t.tx)),
                    if (sub != null) ...[
                      const SizedBox(height: 2),
                      Text(sub!, style: ts(12, 400, color: t.tx3)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              UtSwitch(on),
            ],
          ),
        ),
      ),
    );
  }
}

/// The full-width pill button (56 high on onboarding, 48 elsewhere).
class PillButton extends StatelessWidget {
  const PillButton(
    this.label, {
    super.key,
    required this.onTap,
    this.filled = true,
    this.height = 48,
    this.icon,
  });
  final String label;
  final VoidCallback? onTap;
  final bool filled;
  final double height;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final fg = filled ? t.onAc : t.tx;
    return Tap(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1,
        child: Container(
          height: height,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: filled ? t.ac : null,
            borderRadius: BorderRadius.circular(height / 2),
            border: filled ? null : Border.all(color: t.tx3),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: fg),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(height >= 56 ? 16 : 14, 700, color: fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Text field of the canvas: 52 high, 12 radius, `s2` fill.
class UtField extends StatelessWidget {
  const UtField({
    super.key,
    this.controller,
    this.hint,
    this.obscure = false,
    this.keyboard,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
  });
  final TextEditingController? controller;
  final String? hint;
  final bool obscure, autofocus;
  final TextInputType? keyboard;
  final ValueChanged<String>? onChanged, onSubmitted;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: t.line),
    );
    return TextField(
      controller: controller,
      obscureText: obscure,
      autofocus: autofocus,
      autocorrect: false,
      keyboardType: keyboard,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      style: ts(16, 400, color: t.tx),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: ts(16, 400, color: t.tx3),
        filled: true,
        fillColor: t.s2,
        constraints: const BoxConstraints(minHeight: 52),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(borderSide: BorderSide(color: t.ac)),
      ),
    );
  }
}

/// Three bars bouncing while music plays (`ut-eq` in the canvas).
class EqBars extends StatefulWidget {
  const EqBars({
    super.key,
    required this.color,
    this.running = true,
    this.size = 16,
  });
  final Color color;
  final bool running;
  final double size;

  @override
  State<EqBars> createState() => _EqBarsState();
}

class _EqBarsState extends State<EqBars> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.running) _c.repeat();
  }

  @override
  void didUpdateWidget(EqBars old) {
    super.didUpdateWidget(old);
    widget.running ? _c.repeat() : _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.size,
    height: widget.size,
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final phase in const [0.0, 0.35, 0.7])
            Container(
              width: widget.size / 5,
              height:
                  widget.size *
                  (0.3 + 0.7 * (1 - (2 * ((_c.value + phase) % 1) - 1).abs())),
              color: widget.color,
            ),
        ],
      ),
    ),
  );
}

/// Loads again when the server has newer lists than the kept ones the
/// screen opened with.
mixin Refresh<T extends StatefulWidget> on State<T> {
  /// Starts the requests again; runs inside `setState`.
  ///
  /// A future started here must be marked with `ignore()`: offline, it fails
  /// at once with the check that called for the reload, before the next
  /// build gives it to a builder, and Dart reports an error nobody listens
  /// to yet as uncaught. The builder still gets the error.
  void reload();

  void _fresh() => setState(reload);

  @override
  void initState() {
    super.initState();
    app.fresh.addListener(_fresh);
  }

  @override
  void dispose() {
    app.fresh.removeListener(_fresh);
    super.dispose();
  }
}

/// Pulling [child]'s vertical scroll view down asks the server again, on
/// every open screen. The scroll view needs [AlwaysScrollableScrollPhysics]
/// to be pulled when its page is shorter than the screen.
class Pull extends StatefulWidget {
  const Pull({super.key, required this.child});
  final Widget child;

  @override
  State<Pull> createState() => _PullState();
}

class _PullState extends State<Pull> {
  final _pulled = _Pulled();

  /// The finger is down: the indicator follows it without easing.
  bool _held = false;

  Future<void> _released() async {
    _held = false;
    if (_pulled.busy) return;
    if (_pulled.by.value < _pulled.arm) {
      _pulled.by.value = 0;
      return;
    }
    setState(() => _pulled.busy = true);
    _pulled.by.value = _pulled.arm;
    app.fresh.value++;
    // ponytail: the spinner shows for a fixed time, not until every
    // screen has its answers.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    setState(() => _pulled.busy = false);
    _pulled.by.value = 0;
  }

  @override
  void dispose() {
    _pulled.by.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    final scrolling = ScrollConfiguration.of(context);
    return Stack(
      children: [
        NotificationListener<OverscrollIndicatorNotification>(
          onNotification: (n) {
            // Neither the pull nor its way back is an overscroll to show.
            if (n.depth == 0 && (n.leading || _pulled.back)) {
              n.disallowIndicator();
            }
            return false;
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.depth != 0) return false;
              if (n is ScrollStartNotification) _held = true;
              if (n is ScrollEndNotification) _released();
              return false;
            },
            child: ScrollConfiguration(
              behavior: scrolling.copyWith(
                physics: _RefreshPhysics(
                  _pulled,
                  parent: scrolling.getScrollPhysics(context),
                ),
              ),
              child: widget.child,
            ),
          ),
        ),
        // Not RefreshIndicator: once pulled far enough, its spinner stays
        // down until the finger lets go, whatever way the finger goes.
        ValueListenableBuilder(
          valueListenable: _pulled.by,
          builder: (context, by, _) => AnimatedPositioned(
            duration: _held ? Duration.zero : const Duration(milliseconds: 200),
            top: MediaQuery.paddingOf(context).top + by * .4 - 56,
            left: 0,
            right: 0,
            child: Center(
              child: RefreshProgressIndicator(
                value: _pulled.busy ? null : min(by / _pulled.arm, 1) * .8,
                color: t.ac,
                backgroundColor: t.s2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// How far the top of the page is pulled down, as [_RefreshPhysics] counts it.
class _Pulled {
  final by = ValueNotifier<double>(0);

  /// The pull that asks the server when the finger lets go.
  double arm = 1;

  /// The server is being asked: pulling does nothing more.
  bool busy = false;

  /// The last move gave some of the pull back.
  bool back = false;
}

/// While the top of the page is pulled down, moving back up gives the pull
/// back, and the indicator with it, before the page scrolls. Clamping
/// physics alone scrolls the page at once and leaves the indicator out.
class _RefreshPhysics extends ScrollPhysics {
  const _RefreshPhysics(this.pulled, {super.parent});
  final _Pulled pulled;

  @override
  _RefreshPhysics applyTo(ScrollPhysics? ancestor) =>
      _RefreshPhysics(pulled, parent: buildParent(ancestor));

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    final over = super.applyBoundaryConditions(position, value);
    if (position.axis != Axis.vertical || pulled.busy) return over;
    pulled.back = false;
    if (over < 0 && position.pixels <= position.minScrollExtent) {
      // A quarter of the page asks the server; the little more the pull
      // can hold is play, so the finger's last wobble does not cancel.
      pulled.arm = position.viewportDimension * .25;
      pulled.by.value = min(pulled.by.value - over, pulled.arm * 1.25);
      return over;
    }
    final up = value - position.pixels;
    if (up <= 0 || pulled.by.value <= 0) return over;
    final given = min(up, pulled.by.value);
    pulled.by.value -= given;
    pulled.back = true;
    // What is left of the move scrolls the page as it would have.
    return given == up
        ? given
        : given + super.applyBoundaryConditions(position, value - given);
  }
}

/// Spinner, then [builder]; a plain message when the request fails.
class Loader<T> extends StatelessWidget {
  const Loader({
    super.key,
    required this.future,
    required this.builder,
    this.failed,
  });
  final Future<T> future;
  final Widget Function(BuildContext, T) builder;

  /// What to show around the error's text instead of the text alone.
  final Widget Function(BuildContext, Widget message)? failed;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return FutureBuilder<T>(
      future: future,
      builder: (context, snap) {
        if (snap.hasError) {
          final message = Padding(
            padding: const EdgeInsets.all(24),
            child: Text('${snap.error}', style: ts(14, 400, color: t.tx2)),
          );
          return failed?.call(context, message) ?? message;
        }
        if (!snap.hasData) return const UtSpinner();
        return builder(context, snap.data as T);
      },
    );
  }
}

/// The accent spinner of a list that is loading.
class UtSpinner extends StatelessWidget {
  const UtSpinner({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Center(
      child: SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: UT.of(context).ac,
        ),
      ),
    ),
  );
}

/// The ring of a radio choice, filled with a dot when [on].
class UtRadioDot extends StatelessWidget {
  const UtRadioDot({super.key, required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    const d = Duration(milliseconds: 200);
    return AnimatedContainer(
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
          decoration: BoxDecoration(color: t.ac, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

/// What [future] gives, or nothing at all while it loads, when it fails and
/// when it gives an empty list: for an engine section, which is never shown
/// empty and raises no error.
class IfAny<T> extends StatelessWidget {
  const IfAny({super.key, required this.future, required this.builder});
  final Future<List<T>> future;
  final Widget Function(BuildContext, List<T>) builder;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<T>>(
    future: future,
    builder: (context, snap) {
      final items = snap.hasError ? null : snap.data;
      return items == null || items.isEmpty
          ? const SizedBox.shrink()
          : builder(context, items);
    },
  );
}

/// Bottom sheet of the canvas: 28 radius, handle, optional display title.
Future<T?> showUtSheet<T>(
  BuildContext context, {
  String? title,
  required WidgetBuilder builder,
}) {
  // The route would give the focus back to a text field when the sheet
  // closes, and the keyboard would come up again with it.
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: UT.of(context).scrim,
    builder: (context) {
      // The sheet's own context: a theme change repaints it while it is open.
      final t = UT.of(context);
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: t.s1,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            10,
            20,
            24 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 32,
                      height: 4,
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: t.tx3,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (title != null) ...[
                    Text(title, style: ts(22, 800, display: true, color: t.tx)),
                    const SizedBox(height: 16),
                  ],
                  builder(context),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

const _in = Duration(milliseconds: 320), _out = Duration(milliseconds: 220);

/// A page that draws under the status bar and keeps its content clear of it;
/// [push] does that for the others.
abstract interface class EdgeToEdge {}

/// Opens [page] inside the current tab; the mini player and nav bar stay.
Future<T?> push<T>(BuildContext context, Widget page) {
  var nav = Navigator.of(context);
  final root = Navigator.of(context, rootNavigator: true);
  if (nav == root) {
    // Asked from the player or the queue, which have no tab around them:
    // they close and the page opens in the tab underneath.
    root.popUntil((r) => r.isFirst);
    nav = tabNavs[tab.value].currentState ?? root;
  }
  return nav.push<T>(
    PageRouteBuilder<T>(
      transitionDuration: _in,
      reverseTransitionDuration: _out,
      pageBuilder: (_, _, _) =>
          page is EdgeToEdge ? page : SafeArea(bottom: false, child: page),
      // The two pages never show through each other: entering, the
      // background covers the old page at once and only the content fades
      // in; leaving, the content fades out first, then the background.
      transitionsBuilder: (context, a, _, child) => AnimatedBuilder(
        animation: a,
        builder: (context, child) {
          final back = a.status == AnimationStatus.reverse;
          final v = a.value;
          final content = back
              ? (v * 2 - 1).clamp(0.0, 1.0)
              : easeOut.transform(v);
          return Opacity(
            opacity: back ? (v * 2).clamp(0.0, 1.0) : 1,
            child: ColoredBox(
              color: UT.of(context).bg,
              child: Opacity(
                opacity: content,
                child: Transform.translate(
                  offset: Offset(back ? 0 : 28 * (1 - content), 0),
                  child: child,
                ),
              ),
            ),
          );
        },
        child: child,
      ),
    ),
  );
}

/// Opens [page] over everything (Now Playing, Queue): it slides up, and
/// [SwipeDown] drags it back down. With [pullIn] it follows a finger instead
/// of animating in.
Future<T?> pushRoot<T>(BuildContext context, Widget page, {PullIn? pullIn}) =>
    Navigator.of(context, rootNavigator: true).push<T>(
      PageRouteBuilder<T>(
        // Not opaque: the screen underneath shows while this one is dragged.
        opaque: false,
        transitionDuration: pullIn == null ? _in : Duration.zero,
        reverseTransitionDuration: _out,
        pageBuilder: (_, _, _) => SwipeDown(pullIn: pullIn, child: page),
        transitionsBuilder: (_, a, _, child) => SlideTransition(
          position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(
            // Linear on the way out: an eased start reads as a pause after
            // the finger lets go.
            CurvedAnimation(
              parent: a,
              curve: easeOut,
              reverseCurve: Curves.linear,
            ),
          ),
          child: child,
        ),
      ),
    );

/// Horizontal flick on a cover or the mini player: next or previous track.
void skipOnSwipe(DragEndDetails d) {
  final v = d.primaryVelocity ?? 0;
  if (v < -300) app.next();
  if (v > 300) app.prev();
}

/// A drag that started outside the page (on the mini player) and pulls it in.
class PullIn extends ChangeNotifier {
  double dy = 0;
  double? releasedAt;

  void move(double delta) {
    dy += delta;
    notifyListeners();
  }

  void release(double velocity) {
    releasedAt = velocity;
    notifyListeners();
  }
}

/// Drag down to close the route; the page follows the finger.
class SwipeDown extends StatefulWidget {
  const SwipeDown({super.key, required this.child, this.pullIn});
  final Widget child;
  final PullIn? pullIn;

  @override
  State<SwipeDown> createState() => _SwipeDownState();
}

class _SwipeDownState extends State<SwipeDown> {
  double _dy = 0;
  bool _held = false;
  late bool _opening = widget.pullIn != null;
  late final double _height = MediaQuery.sizeOf(context).height;

  @override
  void initState() {
    super.initState();
    widget.pullIn?.addListener(_pulled);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_opening || _held) return;
    // Off screen before the first frame; setState is not allowed this early.
    final pull = widget.pullIn!;
    _held = true;
    _dy = (_height + pull.dy).clamp(0, _height);
    if (pull.releasedAt != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pulled();
      });
    }
  }

  @override
  void dispose() {
    widget.pullIn?.removeListener(_pulled);
    super.dispose();
  }

  void _pulled() {
    final pull = widget.pullIn!;
    if (pull.releasedAt case final velocity?) {
      pull.removeListener(_pulled);
      _end(velocity);
    } else {
      setState(() {
        _held = true;
        _dy = (_height + pull.dy).clamp(0, _height);
      });
    }
  }

  void _move(double d) => setState(() {
    _held = true;
    _dy = (_dy + d).clamp(0, _height);
  });

  void _end(double velocity) {
    // A flick decides; a slow release goes to the nearer side.
    final close = switch (velocity) {
      > 700 => _dy > 0,
      < -700 => false,
      _ => _dy > (_opening ? _height / 2 : 120),
    };
    setState(() {
      _held = false;
      _opening = false;
      if (!close) _dy = 0;
    });
    if (close) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n is ScrollEndNotification && _held && !_opening) {
            _end(n.dragDetails?.primaryVelocity ?? 0);
          }
          return false;
        },
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            physics: _PullPhysics(
              this,
              parent: ScrollConfiguration.of(context).getScrollPhysics(context),
            ),
          ),
          // Where nothing scrolls, the drag lands here; where a list does, it
          // wins the gesture and [_PullPhysics] hands over what it would waste.
          child: GestureDetector(
            onVerticalDragUpdate: (d) => _move(d.delta.dy),
            onVerticalDragEnd: (d) => _end(d.primaryVelocity ?? 0),
            onVerticalDragCancel: () => _end(0),
            child: AnimatedContainer(
              duration: _held
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: easeOut,
              transform: Matrix4.translationValues(0, _dy, 0),
              child: widget.child,
            ),
          ),
        ),
      );
}

/// Gives the page the part of a list's drag that pulls past its top, and
/// every bit of the drag while the page is pulled down, so that dragging
/// back up raises the page before the list scrolls.
class _PullPhysics extends ScrollPhysics {
  const _PullPhysics(this.page, {super.parent});
  final _SwipeDownState page;

  @override
  _PullPhysics applyTo(ScrollPhysics? ancestor) =>
      _PullPhysics(page, parent: buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    final atTop = position.pixels <= position.minScrollExtent;
    if (position.axis == Axis.vertical &&
        page.mounted &&
        (page._dy > 0 || atTop && offset > 0)) {
      page._move(offset);
      return 0;
    }
    return super.applyPhysicsToUserOffset(position, offset);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) => page.mounted && page._dy > 0
      ? null
      : super.createBallisticSimulation(position, velocity);
}

/// The canvas glyphs that Material Icons has no match for, drawn from the
/// canvas' own SVG paths (24-unit viewBox, round caps).
class UtGlyph extends StatelessWidget {
  const UtGlyph.logo({super.key, required this.size, required this.color})
    : _paint = _logo,
      stroke = 2;
  const UtGlyph.library({
    super.key,
    required this.size,
    required this.color,
    this.stroke = 1.8,
  }) : _paint = _library;

  final double size, stroke;
  final Color color;
  final void Function(Canvas, Paint) _paint;

  static void _logo(Canvas c, Paint p) {
    c.drawCircle(const Offset(12, 12), 9, p);
    c.drawPath(
      Path()
        ..moveTo(5, 14)
        ..cubicTo(7, 11, 9, 17, 12, 14)
        ..cubicTo(15, 11, 17, 11, 19, 14),
      p,
    );
  }

  static void _library(Canvas c, Paint p) {
    c.drawLine(const Offset(4, 4), const Offset(4, 20), p);
    c.drawLine(const Offset(9, 4), const Offset(9, 20), p);
    c.drawLine(const Offset(14, 4), const Offset(20, 20), p);
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _GlyphPainter(_paint, color, stroke),
  );
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.draw, this.color, this.stroke);
  final void Function(Canvas, Paint) draw;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    draw(
      canvas,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.draw != draw || old.color != color || old.stroke != stroke;
}
