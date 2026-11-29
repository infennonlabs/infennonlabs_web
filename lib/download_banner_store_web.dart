import 'dart:js_interop';

import 'package:web/web.dart' as web;

const String _key = 'home-download-banner-closed';

/// The browser's user agent string.
String readUserAgent() {
  try {
    return web.window.navigator.userAgent;
  } catch (_) {
    return '';
  }
}

/// Whether the download banner was closed in this tab. Blocked storage reads as
/// "not closed", so the banner comes back instead of failing.
bool readBannerDismissed() {
  try {
    return web.window.sessionStorage.getItem(_key) == '1';
  } catch (_) {
    return false;
  }
}

/// Remembers that the banner was closed (or its Download was tapped).
void saveBannerDismissed() {
  try {
    web.window.sessionStorage.setItem(_key, '1');
  } catch (_) {
    // Private mode or blocked storage: the banner just returns next time.
  }
}

/// A reload shows the banner again; coming back from a game (history
/// navigation) and a new tab are left alone. Call once at startup.
void clearBannerDismissalOnReload() {
  try {
    final entries = web.window.performance
        .getEntriesByType('navigation')
        .toDart;
    if (entries.isEmpty) return;
    final type = (entries.first as web.PerformanceNavigationTiming).type;
    if (type == 'reload') web.window.sessionStorage.removeItem(_key);
  } catch (_) {
    // Unknown navigation type: keep whatever was stored.
  }
}

/// Only the stub needs a reset; kept so tests can call one name on both.
void resetBannerDismissedForTest() {
  try {
    web.window.sessionStorage.removeItem(_key);
  } catch (_) {}
}
