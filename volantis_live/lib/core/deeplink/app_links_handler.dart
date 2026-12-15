import 'dart:async';
import 'package:flutter/material.dart';
import 'package:app_links/app_links.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'deep_link_route.dart';

class AppLinksHandler {
  static final AppLinks _appLinks = AppLinks();
  static StreamSubscription<Uri>? _linkSubscription;
  static GoRouter? _router;

  static void setRouter(GoRouter router) {
    _router = router;
  }

  /// The stream also delivers the link that launched the app.
  static void init() {
    _linkSubscription ??= _appLinks.uriLinkStream.listen(
      _handleDeepLink,
      onError: (error) => debugPrint('Error listening to link stream: $error'),
    );
  }

  static Future<void> _handleDeepLink(Uri uri) async {
    final router = _router;
    if (router == null || !isAppLink(uri)) return;

    final route = routeForLink(uri);
    if (route != null) {
      router.go(route);
      return;
    }

    // Android sends the app every volantislive.com link. An external browser
    // would send this one straight back, so show it in a browser tab here.
    try {
      await launchUrl(webAddress(uri), mode: LaunchMode.inAppBrowserView);
    } catch (e) {
      debugPrint('Could not open $uri: $e');
    }
  }

  static void dispose() {
    _linkSubscription?.cancel();
    _linkSubscription = null;
  }
}
