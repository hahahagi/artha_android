import 'package:artha_android/core/widgets/artha_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child, {bool disableAnimations = false}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  testWidgets(
    'ArthaAnimatedRupiah rolls to target with tabular figures and respects disableAnimations',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const ArthaAnimatedRupiah(
            amount: 1250000,
            begin: 0,
            forcePlusSign: true,
          ),
        ),
      );
      expect(find.text('Rp 0'), findsOneWidget);

      await tester.pumpAndSettle();
      final textWidget = tester.widget<Text>(find.text('+Rp 1.250.000'));
      expect(
        textWidget.style?.fontFeatures?.any(
          (f) => f.feature == 'tnum' && f.value == 1,
        ),
        isTrue,
      );

      await tester.pumpWidget(
        _wrap(
          const ArthaAnimatedRupiah(amount: 500000, begin: 0),
          disableAnimations: true,
        ),
      );
      expect(find.text('Rp 500.000'), findsOneWidget);
      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'ArthaSpringTap scales on press, forwards taps, and bypasses animation when disabled',
    (tester) async {
      var tapCount = 0;
      await tester.pumpWidget(
        _wrap(
          ArthaSpringTap(
            child: InkWell(
              key: const Key('tap_target'),
              onTap: () => tapCount++,
              child: const SizedBox(
                width: 120,
                height: 48,
                child: Center(child: Text('Tekan')),
              ),
            ),
          ),
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('tap_target'))),
      );
      await tester.pump(const Duration(milliseconds: 50));
      final pressedScale = tester.widget<AnimatedScale>(
        find.byType(AnimatedScale),
      );
      expect(pressedScale.scale, 0.97);

      await gesture.up();
      await tester.pumpAndSettle();
      final releasedScale = tester.widget<AnimatedScale>(
        find.byType(AnimatedScale),
      );
      expect(releasedScale.scale, 1.0);
      expect(tapCount, 1);

      await tester.pumpWidget(
        _wrap(
          const ArthaSpringTap(child: Text('Statis')),
          disableAnimations: true,
        ),
      );
      expect(find.byType(AnimatedScale), findsNothing);
      expect(find.text('Statis'), findsOneWidget);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'ArthaFadeSlide completes staggered delay cleanly and bypasses controller when disabled',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const ArthaFadeSlide(
            delay: Duration(milliseconds: 80),
            duration: Duration(milliseconds: 220),
            child: Text('Halo'),
          ),
        ),
      );
      await tester.pump();
      final initialOpacity = tester.widget<Opacity>(find.byType(Opacity));
      expect(initialOpacity.opacity, 0.0);

      await tester.pumpAndSettle();
      final finalOpacity = tester.widget<Opacity>(find.byType(Opacity));
      expect(finalOpacity.opacity, 1.0);

      await tester.pumpWidget(
        _wrap(
          const ArthaFadeSlide(
            delay: Duration(milliseconds: 80),
            child: Text('Instan'),
          ),
          disableAnimations: true,
        ),
      );
      expect(find.byType(Opacity), findsNothing);
      expect(find.text('Instan'), findsOneWidget);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'ArthaAnimatedBar animates clamped widthFactor and respects disableAnimations',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 200,
            child: ArthaAnimatedBar(
              value: 1.4,
              color: Colors.teal,
              trackColor: Colors.grey,
            ),
          ),
        ),
      );
      await tester.pump();
      final startBar = tester.widget<FractionallySizedBox>(
        find.byType(FractionallySizedBox),
      );
      expect(startBar.widthFactor, 0.0);

      await tester.pumpAndSettle();
      final endBar = tester.widget<FractionallySizedBox>(
        find.byType(FractionallySizedBox),
      );
      expect(endBar.widthFactor, 1.0);

      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 200,
            child: ArthaAnimatedBar(
              value: 0.45,
              color: Colors.teal,
              trackColor: Colors.grey,
            ),
          ),
          disableAnimations: true,
        ),
      );
      final disabledBar = tester.widget<FractionallySizedBox>(
        find.byType(FractionallySizedBox),
      );
      expect(disabledBar.widthFactor, closeTo(0.45, 0.001));
      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
      await tester.pumpAndSettle();
    },
  );
}
