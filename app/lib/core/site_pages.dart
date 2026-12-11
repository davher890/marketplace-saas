import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'env.dart';

/// Opens a URL; replaceable in tests.
typedef UrlOpener = Future<bool> Function(Uri url, {String? webOnlyWindowName});

@visibleForTesting
UrlOpener urlOpener = (url, {webOnlyWindowName}) =>
    launchUrl(url, webOnlyWindowName: webOnlyWindowName);

/// Opens one of the shop's own pages served outside the app (`/nosotros`,
/// `/preguntas-frecuentes`, the privacy policy) in the same tab, like any link
/// within the site. In the Android app it opens the browser.
Future<bool> openSitePage(String path) =>
    urlOpener(Env.sitePage(path), webOnlyWindowName: '_self');
