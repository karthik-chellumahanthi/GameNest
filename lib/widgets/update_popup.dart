import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/remote_config_service.dart';

/// One presentation for both update policies. This sits in the gate's stack,
/// so a policy change never leaves a stale dialog on the navigation stack.
class UpdatePopup extends StatefulWidget {
  const UpdatePopup({
    super.key,
    required this.config,
    this.onLater,
    this.onCheckAgain,
    this.paymentStatus,
  });

  final RemoteConfigSnapshot config;
  final VoidCallback? onLater;
  final VoidCallback? onCheckAgain;
  final String? paymentStatus;

  @override
  State<UpdatePopup> createState() => _UpdatePopupState();
}

class _UpdatePopupState extends State<UpdatePopup> {
  bool _opening = false;
  bool _failed = false;

  Future<void> _openStore() async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _failed = false;
    });
    final uri = Uri.tryParse(widget.config.playstoreUrl.trim());
    var opened = false;
    try {
      opened =
          uri != null &&
          await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Show the error on the card itself, even above a blocked navigator.
    }
    if (!mounted) return;
    setState(() {
      _opening = false;
      _failed = !opened;
    });
    if (opened && !widget.config.needsForceUpdate) widget.onLater?.call();
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.config;
    final required = config.needsForceUpdate;
    final version = config.latestVersion;
    final hasVersion =
        RemoteConfigSnapshot.compareSemver(version, config.currentVersion) >
            0 &&
        (!required ||
            RemoteConfigSnapshot.compareSemver(version, config.minVersion) >=
                0);
    final release = hasVersion
        ? 'GameNest $version'
        : 'the latest version of GameNest';
    final theme = Theme.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        // The forced gate keeps game surfaces and live ads offstage.
        if (required)
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 1.35,
                colors: [Color(0xff6741a2), Color(0xff23183d)],
              ),
            ),
          ),
        ModalBarrier(
          color: required ? null : const Color(0x991c102f),
          dismissible: !required,
          onDismiss: required ? null : widget.onLater,
          semanticsLabel: MaterialLocalizations.of(
            context,
          ).modalBarrierDismissLabel,
        ),
        SafeArea(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: .94, end: 1),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder: (_, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: Dialog(
              elevation: 10,
              shadowColor: const Color(0x88201542),
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              clipBehavior: Clip.antiAlias,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 22,
                vertical: 16,
              ),
              constraints: const BoxConstraints(maxWidth: 352),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AspectRatio(
                      aspectRatio: 2.65,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xff8351e3), Color(0xff50249d)],
                          ),
                        ),
                        child: CustomPaint(painter: _GamepadArt()),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Semantics(
                            header: true,
                            namesRoute: true,
                            child: Text(
                              required ? 'Update Required' : 'Update available',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontSize: 23,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xff251b3c),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            required
                                ? 'Install $release from Google Play to keep playing.'
                                : '$release is ready. You can update now or keep playing.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xff5b536d),
                              fontSize: 15,
                              height: 1.45,
                            ),
                          ),
                          if (widget.paymentStatus case final message?) ...[
                            const SizedBox(height: 12),
                            Text(message, textAlign: TextAlign.center),
                          ],
                          if (_failed) ...[
                            const SizedBox(height: 12),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                'Couldn’t open Google Play. Try again or search for GameNest in the Play Store.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 52),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              backgroundColor: Colors.deepPurple,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              textStyle: theme.textTheme.labelLarge?.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onPressed: _opening ? null : _openStore,
                            icon: const Icon(Icons.download_rounded, size: 21),
                            label: Text(
                              _opening
                                  ? 'Opening Google Play…'
                                  : 'Update on Google Play',
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(height: 4),
                          TextButton(
                            onPressed: required
                                ? widget.onCheckAgain
                                : widget.onLater,
                            child: Text(
                              required
                                  ? widget.onCheckAgain == null
                                        ? 'Checking...'
                                        : 'Check Again'
                                  : 'Later',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Vector art in a 318 × 120 view box, with no additional bitmap assets.
class _GamepadArt extends CustomPainter {
  const _GamepadArt();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 318, size.height / 120);
    canvas.translate(159, 60);
    final ink = Paint()..isAntiAlias = true;
    for (final radius in [116.0, 86.0, 62.0]) {
      canvas.drawCircle(
        Offset.zero,
        radius,
        ink..color = const Color(0x0effffff),
      );
    }
    const mint = Color(0xff72f3d1);
    const gold = Color(0xffffd569);
    const purple = Color(0xff5531a5);
    for (final (x, y, r, color) in [
      (-96.0, -16.0, 7.0, gold),
      (87.0, -28.0, 6.0, mint),
      (-72.0, 28.0, 4.5, mint),
      (109.0, 18.0, 4.0, gold),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y - r)
          ..lineTo(x + r * .32, y - r * .32)
          ..lineTo(x + r, y)
          ..lineTo(x + r * .32, y + r * .32)
          ..lineTo(x, y + r)
          ..lineTo(x - r * .32, y + r * .32)
          ..lineTo(x - r, y)
          ..lineTo(x - r * .32, y - r * .32)
          ..close(),
        ink..color = color,
      );
    }
    for (final point in const [
      Offset(-122, 18),
      Offset(-60, -34),
      Offset(69, 12),
      Offset(121, -16),
    ]) {
      canvas.drawCircle(point, 2.2, ink..color = const Color(0x99ffffff));
    }
    canvas.save();
    canvas.rotate(-.12);
    final pad = Path()
      ..moveTo(-25, -23)
      ..cubicTo(-43, -24, -46, -9, -51, 18)
      ..cubicTo(-55, 38, -39, 40, -27, 24)
      ..lineTo(-19, 14)
      ..lineTo(19, 14)
      ..lineTo(27, 24)
      ..cubicTo(39, 40, 55, 38, 51, 18)
      ..cubicTo(46, -9, 43, -24, 25, -23)
      ..close();
    canvas.drawShadow(pad, const Color(0xff230c66), 8, true);
    canvas.drawPath(
      pad.shift(const Offset(0, 4)),
      ink..color = const Color(0xffc5b6f7),
    );
    canvas.drawPath(pad, ink..color = Colors.white);
    for (final bar in const [Size(22, 7), Size(7, 22)]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: const Offset(-27, -4),
            width: bar.width,
            height: bar.height,
          ),
          const Radius.circular(2),
        ),
        ink..color = purple,
      );
    }
    for (final (point, color) in const [
      (Offset(26, -12), Color(0xffffb22b)),
      (Offset(26, 4), Color(0xff8161e2)),
      (Offset(18, -4), Color(0xff18bda4)),
      (Offset(34, -4), Color(0xffff547d)),
    ]) {
      canvas.drawCircle(point, 3.7, ink..color = color);
    }
    canvas.restore();
    const badge = Offset(42, 19);
    canvas.drawCircle(badge, 19, ink..color = purple);
    canvas.drawCircle(badge, 16.5, ink..color = mint);
    canvas.drawPath(
      Path()
        ..moveTo(42, 27)
        ..lineTo(42, 11)
        ..moveTo(35, 18)
        ..lineTo(42, 11)
        ..lineTo(49, 18),
      ink
        ..color = const Color(0xff254458)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_GamepadArt oldDelegate) => false;
}
