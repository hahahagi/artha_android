import 'package:flutter/material.dart';

import '../utils/currency_formatter.dart';

/// Durasi default finite untuk seluruh micro-interaction Artha.
const Duration kArthaMotionFast = Duration(milliseconds: 180);
const Duration kArthaMotionBase = Duration(milliseconds: 260);
const Duration kArthaMotionSlow = Duration(milliseconds: 300);

/// Animasi angka Rupiah bergulir halus dengan tabular figures.
///
/// Selalu memakai durasi finite dan menghormati pengaturan `disableAnimations`.
class ArthaAnimatedRupiah extends StatelessWidget {
  final int amount;
  final bool forcePlusSign;
  final double? begin;
  final Key? textKey;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;
  final TextAlign? textAlign;
  final Duration duration;
  final Curve curve;

  const ArthaAnimatedRupiah({
    super.key,
    required this.amount,
    this.forcePlusSign = false,
    this.begin,
    this.textKey,
    this.style,
    this.maxLines,
    this.overflow,
    this.softWrap,
    this.textAlign,
    this.duration = kArthaMotionBase,
    this.curve = Curves.easeOutCubic,
  });

  TextStyle _resolveTabularStyle() {
    final existing = style?.fontFeatures;
    final hasTabular =
        existing != null &&
        existing.any((f) => f.feature == 'tnum' && f.value == 1);
    final mergedFeatures = hasTabular
        ? existing
        : <FontFeature>[...?existing, const FontFeature.tabularFigures()];
    return (style ?? const TextStyle()).copyWith(fontFeatures: mergedFeatures);
  }

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = _resolveTabularStyle();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    if (disableAnimations) {
      return Text(
        formatRupiah(amount, forcePlusSign: forcePlusSign),
        key: textKey,
        maxLines: maxLines,
        overflow: overflow,
        softWrap: softWrap,
        textAlign: textAlign,
        style: effectiveStyle,
      );
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: begin, end: amount.toDouble()),
      duration: duration,
      curve: curve,
      builder: (context, value, _) {
        return Text(
          formatRupiah(value.round(), forcePlusSign: forcePlusSign),
          key: textKey,
          maxLines: maxLines,
          overflow: overflow,
          softWrap: softWrap,
          textAlign: textAlign,
          style: effectiveStyle,
        );
      },
    );
  }
}

/// Efek tekan membal ringan (scale 0.97 -> 1.0) tanpa mengganggu hit-test child.
class ArthaSpringTap extends StatefulWidget {
  final Widget child;
  final double pressedScale;
  final Duration duration;
  final Curve curve;

  const ArthaSpringTap({
    super.key,
    required this.child,
    this.pressedScale = 0.97,
    this.duration = kArthaMotionFast,
    this.curve = Curves.easeOutBack,
  });

  @override
  State<ArthaSpringTap> createState() => _ArthaSpringTapState();
}

class _ArthaSpringTapState extends State<ArthaSpringTap> {
  bool _isPressed = false;

  void _setPressed(bool value) {
    if (_isPressed == value || !mounted) return;
    setState(() => _isPressed = value);
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _isPressed ? widget.pressedScale : 1.0,
        duration: widget.duration,
        curve: widget.curve,
        child: widget.child,
      ),
    );
  }
}

/// Transisi masuk halus (offset Y + opacity) finite dengan delay opsional.
///
/// Delay direpresentasikan sebagai `Interval` pada satu `AnimationController`
/// agar tidak meninggalkan `Timer` aktif saat unmount atau widget test.
class ArthaFadeSlide extends StatefulWidget {
  final Widget child;
  final Duration duration;
  final Duration delay;
  final double offsetY;
  final Curve curve;

  const ArthaFadeSlide({
    super.key,
    required this.child,
    this.duration = kArthaMotionBase,
    this.delay = Duration.zero,
    this.offsetY = 10,
    this.curve = Curves.easeOutCubic,
  });

  @override
  State<ArthaFadeSlide> createState() => _ArthaFadeSlideState();
}

class _ArthaFadeSlideState extends State<ArthaFadeSlide>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _progress;
  bool _started = false;

  void _ensureAnimation(bool disableAnimations) {
    if (disableAnimations) {
      _controller?.dispose();
      _controller = null;
      _progress = null;
      return;
    }
    if (_controller != null) return;

    final delayMs = widget.delay.inMilliseconds < 0
        ? 0
        : widget.delay.inMilliseconds;
    final durMs = widget.duration.inMilliseconds <= 0
        ? 1
        : widget.duration.inMilliseconds;
    final totalMs = delayMs + durMs;

    final controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    );
    final beginInterval = totalMs > 0 ? delayMs / totalMs : 0.0;
    _progress = CurvedAnimation(
      parent: controller,
      curve: Interval(beginInterval, 1.0, curve: widget.curve),
    );
    _controller = controller;
    if (!_started) {
      _started = true;
      controller.forward();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    _ensureAnimation(disableAnimations);

    final progress = _progress;
    if (disableAnimations || progress == null) {
      return widget.child;
    }

    return AnimatedBuilder(
      animation: progress,
      child: widget.child,
      builder: (context, child) {
        final t = progress.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, widget.offsetY * (1.0 - t)),
            child: child,
          ),
        );
      },
    );
  }
}

/// Bar progres flat dengan animasi lebar halus (finite).
class ArthaAnimatedBar extends StatelessWidget {
  final double value;
  final double begin;
  final Color color;
  final Color trackColor;
  final double height;
  final BorderRadiusGeometry borderRadius;
  final Duration duration;
  final Curve curve;

  const ArthaAnimatedBar({
    super.key,
    required this.value,
    this.begin = 0.0,
    required this.color,
    required this.trackColor,
    this.height = 6,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.duration = const Duration(milliseconds: 280),
    this.curve = Curves.easeOutCubic,
  });

  @override
  Widget build(BuildContext context) {
    final target = value.clamp(0.0, 1.0);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    Widget buildTrack(double widthFactor) {
      return ClipRRect(
        borderRadius: borderRadius,
        child: SizedBox(
          height: height,
          child: Stack(
            children: [
              Positioned.fill(child: ColoredBox(color: trackColor)),
              FractionallySizedBox(
                widthFactor: widthFactor.clamp(0.0, 1.0),
                heightFactor: 1,
                child: ColoredBox(color: color),
              ),
            ],
          ),
        ),
      );
    }

    if (disableAnimations) {
      return buildTrack(target);
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: begin.clamp(0.0, 1.0), end: target),
      duration: duration,
      curve: curve,
      builder: (context, animatedValue, _) => buildTrack(animatedValue),
    );
  }
}
