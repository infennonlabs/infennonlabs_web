import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:infennon_labs_home/download_banner.dart';
import 'package:infennon_labs_home/download_banner_store.dart';
import 'package:infennon_labs_home/grade_filter_store.dart';
import 'package:infennon_labs_home/home_platform.dart';
import 'package:infennon_labs_home/main.dart';

void main() {
  group('platformFrom', () {
    test('iOS and Android come from the Flutter platform', () {
      expect(platformFrom('', TargetPlatform.iOS), HomePlatform.ios);
      expect(platformFrom('', TargetPlatform.android), HomePlatform.android);
    });

    test('Silk (Fire tablet) is Amazon even though it reports Android', () {
      const silk =
          'Mozilla/5.0 (Linux; Android 11; KFTRWI) AppleWebKit/537.36 (KHTML, '
          'like Gecko) Silk/120.4.1 like Chrome/120.0.0.0 Safari/537.36';
      expect(platformFrom(silk, TargetPlatform.android), HomePlatform.amazon);
      // Silk in desktop mode reports Linux.
      expect(
        platformFrom(
          'Mozilla/5.0 (X11; Linux x86_64) Silk/120.4.1',
          TargetPlatform.linux,
        ),
        HomePlatform.amazon,
      );
    });

    test('a KF model code alone is enough', () {
      expect(
        platformFrom(
          'Mozilla/5.0 (Linux; Android 9; KFMAWI)',
          TargetPlatform.android,
        ),
        HomePlatform.amazon,
      );
    });

    test('desktop and unknown are other', () {
      expect(platformFrom('Chrome', TargetPlatform.macOS), HomePlatform.other);
      expect(
        platformFrom('Chrome', TargetPlatform.windows),
        HomePlatform.other,
      );
      expect(platformFrom('Chrome', TargetPlatform.linux), HomePlatform.other);
    });

    test('an ordinary Android phone is not Amazon', () {
      expect(
        platformFrom(
          'Mozilla/5.0 (Linux; Android 14; Pixel 8) Chrome/120 Mobile Safari/537.36',
          TargetPlatform.android,
        ),
        HomePlatform.android,
      );
    });
  });

  group('phone home', () {
    final launched = <MethodCall>[];

    setUp(() {
      saveGradeLabel(null);
      saveSubjectLabel(null);
      resetBannerDismissedForTest();
      launched.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/url_launcher'),
            (MethodCall call) async {
              launched.add(call);
              return true;
            },
          );
    });

    tearDown(() {
      debugHomePlatform = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/url_launcher'),
            null,
          );
    });

    Future<void> pumpHome(
      WidgetTester tester,
      HomePlatform platform, {
      Size size = const Size(390, 844),
    }) async {
      debugHomePlatform = platform;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const InfennonLabsApp());
      // Let the staggered card reveal finish.
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    final banner = find.byKey(const ValueKey<String>('download-banner'));

    testWidgets('Android phone: Play Now only on tiles, plus the banner', (
      tester,
    ) async {
      await pumpHome(tester, HomePlatform.android);
      expect(banner, findsOneWidget);
      expect(find.text('Google Play'), findsOneWidget);
      expect(find.text('Play Now'), findsWidgets);
      // The tiles carry no store or coming-soon badges; "Download" is the banner's.
      expect(find.text('Download'), findsOneWidget);
      // Placeholder tiles say "Coming Soon" under the name and carry no store
      // badges: the trailing "Coming Soon" tile plus the six holiday
      // placeholders (Valentine's through 4th of July).
      expect(
        find.byKey(const ValueKey<String>('coming-soon-pill')),
        findsNWidgets(7),
      );
      expect(find.text('Coming soon'), findsNothing);
      for (final String holiday in <String>[
        "Valentine's Day",
        "St Patrick's Day",
        'Easter',
        "Mother's Day",
        "Father's Day",
        '4th of July',
      ]) {
        expect(find.text(holiday), findsOneWidget);
      }
    });

    testWidgets('Amazon phone gets the Amazon banner', (tester) async {
      await pumpHome(tester, HomePlatform.amazon);
      expect(find.text('Amazon Appstore'), findsOneWidget);
    });

    testWidgets('iPhone: Play Now only, plus the App Store banner', (
      tester,
    ) async {
      await pumpHome(tester, HomePlatform.ios);
      expect(banner, findsOneWidget);
      expect(find.text('App Store'), findsOneWidget);
      expect(find.text('Play Now'), findsWidgets);
      expect(find.text('Download'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('download-banner-download')),
      );
      await tester.pump();
      expect(launched.first.arguments.toString(), contains('id6835617813'));
    });

    testWidgets(
      'unknown platform on a phone keeps the four badges and no banner',
      (tester) async {
        await pumpHome(tester, HomePlatform.other);
        expect(banner, findsNothing);
        expect(find.text('Download'), findsWidgets);
      },
    );

    testWidgets('iPad keeps the four badges and gets the App Store banner', (
      tester,
    ) async {
      // Cards overflow a little under the test font; that is not what this checks.
      final previous = FlutterError.onError;
      FlutterError.onError = (FlutterErrorDetails d) {
        if (!d.exceptionAsString().contains('overflowed')) previous?.call(d);
      };
      addTearDown(() => FlutterError.onError = previous);
      await pumpHome(tester, HomePlatform.ios, size: const Size(820, 1180));
      expect(find.text('App Store'), findsOneWidget);
      expect(tester.getSize(banner).width, lessThanOrEqualTo(520));
      // Only the trailing placeholder tile still says it.
      expect(find.byTooltip('iOS coming soon'), findsNothing);
      expect(find.byTooltip('Download on iOS'), findsWidgets);
      expect(find.text('Download'), findsWidgets);
    });

    final storeButtons = find.byKey(const ValueKey<String>('store-ios'));

    void ignoreOverflow() {
      // The test font is wider than the real one; layout is checked elsewhere.
      final previous = FlutterError.onError;
      FlutterError.onError = (FlutterErrorDetails d) {
        if (!d.exceptionAsString().contains('overflowed')) previous?.call(d);
      };
      addTearDown(() => FlutterError.onError = previous);
    }

    testWidgets('store buttons show on a computer only', (tester) async {
      ignoreOverflow();
      await pumpHome(tester, HomePlatform.other, size: const Size(1280, 900));
      expect(storeButtons, findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('store-android')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('store-amazon')),
        findsOneWidget,
      );
      expect(banner, findsNothing);
    });

    for (final platform in <HomePlatform>[
      HomePlatform.ios,
      HomePlatform.android,
      HomePlatform.amazon,
    ]) {
      testWidgets('a ${platform.name} tablet has a banner, not buttons', (
        tester,
      ) async {
        ignoreOverflow();
        await pumpHome(tester, platform, size: const Size(820, 1180));
        expect(storeButtons, findsNothing);
        expect(banner, findsOneWidget);
      });
    }

    testWidgets('a Fire tablet uses the compact cards', (tester) async {
      ignoreOverflow();
      await pumpHome(tester, HomePlatform.amazon, size: const Size(600, 1024));
      expect(find.text('Play Now'), findsWidgets);
      // The only Download is the banner's.
      expect(find.text('Download'), findsOneWidget);
    });

    testWidgets('Back to top sits above the banner, not on it', (tester) async {
      await pumpHome(tester, HomePlatform.android);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pump(const Duration(milliseconds: 500));
      final top = tester.getRect(find.text('Back to top'));
      final bar = tester.getRect(banner);
      expect(top.bottom, lessThanOrEqualTo(bar.top));
    });

    testWidgets(
      'Back to top returns to the bottom inset once the banner closes',
      (tester) async {
        await pumpHome(tester, HomePlatform.android);
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -2000),
        );
        await tester.pump(const Duration(milliseconds: 500));
        final raised = tester.getRect(find.text('Back to top')).bottom;
        await tester.tap(
          find.byKey(const ValueKey<String>('download-banner-close')),
        );
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          tester.getRect(find.text('Back to top')).bottom,
          greaterThan(raised),
        );
      },
    );

    testWidgets('Close hides the banner and it stays hidden coming back', (
      tester,
    ) async {
      await pumpHome(tester, HomePlatform.android);
      await tester.tap(
        find.byKey(const ValueKey<String>('download-banner-close')),
      );
      await tester.pump();
      expect(banner, findsNothing);
      expect(readBannerDismissed(), isTrue);

      // Back from a game: the page is built again in the same tab.
      await tester.pumpWidget(const SizedBox());
      await pumpHome(tester, HomePlatform.android);
      expect(banner, findsNothing);
    });

    testWidgets('a fresh visit shows the banner again', (tester) async {
      await pumpHome(tester, HomePlatform.android);
      await tester.tap(
        find.byKey(const ValueKey<String>('download-banner-close')),
      );
      await tester.pump();
      resetBannerDismissedForTest(); // new tab, or a reload
      await tester.pumpWidget(const SizedBox());
      await pumpHome(tester, HomePlatform.android);
      expect(banner, findsOneWidget);
    });

    testWidgets('Download opens the store and hides the banner', (
      tester,
    ) async {
      await pumpHome(tester, HomePlatform.android);
      await tester.tap(
        find.byKey(const ValueKey<String>('download-banner-download')),
      );
      await tester.pump();
      expect(banner, findsNothing);
      expect(readBannerDismissed(), isTrue);
      expect(launched, isNotEmpty);
      expect(launched.first.arguments.toString(), contains('play.google.com'));
    });

    testWidgets('banner has a 48px close target and fits its reserved height', (
      tester,
    ) async {
      await pumpHome(tester, HomePlatform.android);
      final close = tester.getSize(
        find.byKey(const ValueKey<String>('download-banner-close')),
      );
      expect(close.width, greaterThanOrEqualTo(48));
      expect(close.height, greaterThanOrEqualTo(48));
      expect(tester.getSize(banner).height, kDownloadBannerHeight);
    });
  });
}
