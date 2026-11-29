import 'package:flutter/material.dart';

import 'home_platform.dart';

/// Height the banner takes, so the page and Back to top can make room for it.
const double kDownloadBannerHeight = 64;

/// Gap under the banner, above the bottom of the screen.
const double kDownloadBannerInset = 12;

/// Pinned bottom banner offering the store app for [platform] (Android or
/// Amazon). [onDownload] opens the store; [onClose] hides the banner.
class DownloadBanner extends StatelessWidget {
  const DownloadBanner({
    super.key,
    required this.platform,
    required this.onDownload,
    required this.onClose,
  });

  final HomePlatform platform;
  final VoidCallback onDownload;
  final VoidCallback onClose;

  static const Color _navy = Color(0xFF14213D);
  static const Color _gold = Color(0xFFFFC857);

  @override
  Widget build(BuildContext context) {
    final amazon = platform == HomePlatform.amazon;
    final title = amazon
        ? 'Get it on Amazon Appstore'
        : 'Get it on Google Play';
    // Large system text must not grow the banner past the room reserved for it.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2);
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: scaler),
      child: Semantics(
        container: true,
        label: title,
        child: Container(
          key: const ValueKey<String>('download-banner'),
          height: kDownloadBannerHeight,
          padding: const EdgeInsets.fromLTRB(14, 0, 4, 0),
          decoration: BoxDecoration(
            color: _navy,
            borderRadius: BorderRadius.circular(18),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: <Widget>[
              Icon(
                amazon ? Icons.shopping_bag_rounded : Icons.android_rounded,
                color: Colors.white,
                size: 26,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: _gold,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  key: const ValueKey<String>('download-banner-download'),
                  borderRadius: BorderRadius.circular(999),
                  onTap: onDownload,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Text(
                      'Download',
                      style: TextStyle(
                        color: _navy,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey<String>('download-banner-close'),
                tooltip: 'Close',
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded, color: Colors.white70),
                // 48px tap target even though the glyph is small.
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
