bool _dismissed = false;

/// The browser's user agent string; empty off the web.
String readUserAgent() => '';

/// Whether the download banner was closed in this tab.
bool readBannerDismissed() => _dismissed;

/// Remembers that the banner was closed (or its Download was tapped).
void saveBannerDismissed() => _dismissed = true;

/// Forgets the closed flag; a no-op off the web, where nothing survives a reload.
void clearBannerDismissalOnReload() {}

/// Test hook: back to a fresh visit.
void resetBannerDismissedForTest() => _dismissed = false;
