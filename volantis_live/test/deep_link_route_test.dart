import 'package:flutter_test/flutter_test.dart';
import 'package:volantis_live/core/deeplink/deep_link_route.dart';

void main() {
  String? route(String link) => routeForLink(Uri.parse(link));

  test('accepts the website and the banner scheme, nothing else', () {
    expect(isAppLink(Uri.parse('https://volantislive.com/acme')), isTrue);
    expect(isAppLink(Uri.parse('https://www.volantislive.com/acme')), isTrue);
    expect(isAppLink(Uri.parse('volantislive://open/acme')), isTrue);
    expect(isAppLink(Uri.parse('https://evil.com/acme')), isFalse);
    expect(isAppLink(Uri.parse('https://volantislive.com.evil.com/a')), isFalse);
  });

  test('maps website links to app screens', () {
    expect(route('https://volantislive.com/'), '/home');
    expect(route('https://volantislive.com/listen'), '/home');
    expect(route('https://volantislive.com/acme'), '/company/acme');
    expect(route('https://volantislive.com/acme/'), '/company/acme');
    expect(
      route('https://volantislive.com/acme/sunday-show?utm=x'),
      '/company/acme/stream/sunday-show',
    );
    expect(
      route('https://volantislive.com/acme/recording/12'),
      '/company/acme/recording/12',
    );
    expect(
      route('https://volantislive.com/acme/playlists/best-of'),
      '/company/acme/playlist/best-of',
    );
    expect(
      route('volantislive://open/acme/playlist/best-of'),
      '/company/acme/playlist/best-of',
    );
  });

  test('leaves website-only pages to the browser', () {
    expect(route('https://volantislive.com/meeting/abc'), isNull);
    expect(route('https://volantislive.com/pricing'), isNull);
    expect(route('https://volantislive.com/verify-email?token=1'), isNull);
    expect(
      webAddress(Uri.parse('volantislive://open/verify-email?token=1'))
          .toString(),
      'https://volantislive.com/verify-email?token=1',
    );
  });

  test('does not let encoded slashes reach other routes', () {
    expect(route('https://volantislive.com/..%2Fcreator'), '/home');
    expect(route('https://volantislive.com/acme%2Fx'), '/home');
  });
}
