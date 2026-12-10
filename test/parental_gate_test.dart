import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_settings_shared/game_settings_shared.dart';
import 'package:infennon_labs_home/main.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _FakeLauncher extends UrlLauncherPlatform {
  final List<String> opened = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    return true;
  }
}

/// The home's ticker never settles, so step the clock instead.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

Future<void> _answer(WidgetTester tester, int value) async {
  for (final digit in '$value'.split('')) {
    await tester.tap(find.byKey(Key('parental-gate-key-$digit')));
    await tester.pump();
  }
  await tester.tap(find.byKey(const Key('parental-gate-key-ok')));
  await _settle(tester);
}

int _solve(WidgetTester tester) {
  final String prompt = tester
      .widget<Text>(find.byKey(const Key('parental-gate-problem')))
      .data!;
  final List<int> n = RegExp(
    r'\d+',
  ).allMatches(prompt).map((m) => int.parse(m[0]!)).toList();
  return prompt.contains('+') ? n[0] + n[1] : n[0] * n[1];
}

Future<_FakeLauncher> _pumpHome(WidgetTester tester) async {
  ParentalGate.reset();
  final launcher = _FakeLauncher();
  UrlLauncherPlatform.instance = launcher;
  tester.view.physicalSize = const Size(1200, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  // Cards overflow a little under the test font (see widget_test.dart).
  final previous = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails d) {
    if (!d.exceptionAsString().contains('overflowed')) previous?.call(d);
  };
  addTearDown(() => FlutterError.onError = previous);
  await tester.pumpWidget(const InfennonLabsApp());
  await _settle(tester);
  return launcher;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    500,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder);
  await _settle(tester);
  await tester.tap(finder);
  await _settle(tester);
}

void main() {
  final Map<String, (String, String)> links = <String, (String, String)>{
    'Privacy Policy': ('Privacy Policy', 'https://infennonlabs.com/privacy'),
    'Terms of Service': ('Terms of Service', 'https://infennonlabs.com/terms'),
    'contact@infennonlabs.com': ('Contact Us', 'mailto:contact@'),
    'partners@infennonlabs.com': ('Contact Us', 'mailto:partners@'),
    'support@infennonlabs.com': ('Contact Us', 'mailto:support@'),
    'GoFundMe': ('Donate', 'https://gofund.me/'),
  };

  for (final MapEntry<String, (String, String)> link in links.entries) {
    testWidgets('${link.key} opens only after the parental gate', (
      tester,
    ) async {
      final launcher = await _pumpHome(tester);
      final (String title, String url) = link.value;

      await _tap(tester, find.text(link.key));
      final gate = find.byKey(const Key('parental-gate'));
      expect(gate, findsOneWidget);
      expect(
        find.descendant(of: gate, matching: find.text(title)),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('parental-gate-cancel')));
      await _settle(tester);
      expect(launcher.opened, isEmpty);

      await _tap(tester, find.text(link.key));
      await _answer(tester, _solve(tester));
      expect(launcher.opened, isEmpty);
      await _answer(tester, _solve(tester));
      expect(launcher.opened.single, startsWith(url));
    });
  }
}
