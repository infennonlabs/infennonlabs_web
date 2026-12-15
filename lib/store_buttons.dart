import 'package:flutter/material.dart';

import 'brand_theme.dart';
import 'home_platform.dart';

/// The gold ring a ticker click puts on a store button or banner.
const Color kStoreRing = Color(0xFFF2A900);

List<BoxShadow> get kStoreRingGlow => <BoxShadow>[
  BoxShadow(
    color: kStoreRing.withValues(alpha: 0.75),
    blurRadius: 22,
    spreadRadius: 3,
  ),
];

/// The three store links at the top of the page, on computers only: stacked at
/// the right, or in a [row] under the tagline when the window is narrow.
class StoreButtons extends StatelessWidget {
  const StoreButtons({
    super.key,
    required this.urls,
    required this.onOpen,
    required this.wrap,
    this.row = false,
  });

  final Map<HomePlatform, String> urls;
  final ValueChanged<String> onOpen;

  /// Lets the page key and ring each button for the ticker.
  final Widget Function(HomePlatform platform, Widget button) wrap;
  final bool row;

  Widget _button(HomePlatform platform, String small, String big) {
    final Widget icon = switch (platform) {
      HomePlatform.ios => const Icon(
        Icons.apple,
        color: Colors.white,
        size: 30,
      ),
      HomePlatform.android => const Icon(
        Icons.android_rounded,
        color: Colors.white,
        size: 29,
      ),
      _ => Image.asset(
        'assets/images/amazon_apps.png',
        width: 30,
        color: Colors.white,
        colorBlendMode: BlendMode.srcIn,
      ),
    };
    return wrap(
      platform,
      Semantics(
        button: true,
        label: '$small $big',
        excludeSemantics: true,
        child: Material(
          key: ValueKey<String>('store-${platform.name}'),
          color: BrandTheme.ocean,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => onOpen(urls[platform]!),
            child: SizedBox(
              width: row ? 182 : 252,
              height: 60,
              child: Row(
                children: <Widget>[
                  SizedBox(width: row ? 10 : 18),
                  SizedBox(width: 32, child: Center(child: icon)),
                  SizedBox(width: row ? 8 : 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          small,
                          maxLines: 1,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: row ? 11 : 12,
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            big,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: row ? 15 : 17,
                              fontWeight: FontWeight.w900,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> buttons = <Widget>[
      _button(HomePlatform.ios, 'Download on the', 'App Store'),
      _button(HomePlatform.android, 'Get it on', 'Google Play'),
      _button(HomePlatform.amazon, 'Get it on', 'Amazon Appstore'),
    ];
    if (row) return Wrap(spacing: 10, runSpacing: 10, children: buttons);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: buttons,
      ),
    );
  }
}
