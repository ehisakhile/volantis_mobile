/// Hosts whose links belong to the app. `open` is the custom scheme,
/// volantislive://open/{path}, used by the website's "Open app" banner.
const _webHosts = {'volantislive.com', 'www.volantislive.com'};

/// First path segments that are pages of the website, not channels. Keep in
/// step with volantis_webapp/src/app and its apple-app-site-association.
const _webOnly = {
  'about', 'api', 'contact', 'creator', 'dashboard', 'delete-account',
  'features', 'forgot-password', 'how-it-works', 'login', 'media-proxy',
  'meeting', 'pricing', 'privacy-policy', 'resend-verification', 'signup',
  'solutions', 'subscription', 'terms-of-service', 'user', 'verify-email', //
};

bool isAppLink(Uri uri) {
  final host = uri.host.toLowerCase();
  if (uri.scheme == 'volantislive') return host == 'open';
  return _webHosts.contains(host);
}

/// The in-app route for a link, or null when only the website has that page.
String? routeForLink(Uri uri) {
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.isEmpty) return '/home';

  final first = segments.first.toLowerCase();
  if (first == 'listen') return '/home';
  if (_webOnly.contains(first)) return null;
  if (segments.any(_isUnsafe)) return '/home';

  final company = '/company/${Uri.encodeComponent(segments.first)}';
  if (segments.length == 1) return company;
  if (segments.length == 2) {
    return '$company/stream/${Uri.encodeComponent(segments[1])}';
  }
  if (segments.length == 3) {
    final id = Uri.encodeComponent(segments[2]);
    switch (segments[1].toLowerCase()) {
      case 'recording':
        return '$company/recording/$id';
      case 'playlist':
      case 'playlists':
        return '$company/playlist/$id';
    }
  }
  return company;
}

/// The website address of a link, for opening it in a browser.
Uri webAddress(Uri uri) =>
    uri.replace(scheme: 'https', host: 'volantislive.com');

bool _isUnsafe(String segment) =>
    segment.contains('/') ||
    segment.contains(r'\') ||
    segment.contains('..') ||
    RegExp(r'[\x00-\x1F\x7F]').hasMatch(segment);
