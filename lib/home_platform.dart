import 'package:flutter/foundation.dart';

import 'download_banner_store.dart';

/// The device the home is open on, as far as the browser tells us.
enum HomePlatform { ios, android, amazon, other }

/// Phones are narrower than this; iPads, large tablets and desktop are not.
const double kPhoneWidth = 600;

/// Silk is the Fire tablet browser; Fire models report a `KF…` code.
final RegExp _amazonAgent = RegExp(r'\bSilk/|\bKF[A-Z]{2,}\b');

/// Classifies a device from its user agent and Flutter's platform. Pure, so it
/// can be tested. Silk reports Android, so Amazon is found from the agent.
HomePlatform platformFrom(String userAgent, TargetPlatform target) {
  if (_amazonAgent.hasMatch(userAgent)) return HomePlatform.amazon;
  return switch (target) {
    TargetPlatform.iOS => HomePlatform.ios,
    TargetPlatform.android => HomePlatform.android,
    _ => HomePlatform.other,
  };
}

/// Tests set this to pretend to be a platform.
@visibleForTesting
HomePlatform? debugHomePlatform;

/// The platform this page is running on. Flutter web already reports an iPad
/// that poses as a Mac as iOS.
HomePlatform detectHomePlatform() =>
    debugHomePlatform ?? platformFrom(readUserAgent(), defaultTargetPlatform);
