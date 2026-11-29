/// Browser facts the phone home needs: the user agent (to spot a Fire tablet)
/// and whether the download banner was closed in this tab.
///
/// The closed flag lives in `sessionStorage`, so coming back from a game keeps
/// the banner closed, a new tab or a later visit shows it again, and a reload
/// shows it again too (see [clearBannerDismissalOnReload]).
library;

export 'download_banner_store_stub.dart'
    if (dart.library.js_interop) 'download_banner_store_web.dart';
