import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'env.dart';

/// Opens a URL; replaceable in tests.
typedef UrlOpener =
    Future<bool> Function(
      Uri url, {
      String? webOnlyWindowName,
      LaunchMode mode,
    });

@visibleForTesting
UrlOpener urlOpener =
    (url, {webOnlyWindowName, mode = LaunchMode.platformDefault}) =>
        launchUrl(url, webOnlyWindowName: webOnlyWindowName, mode: mode);

/// Opens one of the shop's own pages served outside the app (`/nosotros`,
/// `/preguntas-frecuentes`, `/privacidad`) in the same tab, like any link
/// within the site. In the Android app it opens the browser.
Future<bool> openSitePage(String path) =>
    urlOpener(Env.sitePage(path), webOnlyWindowName: '_self');

/// Opens one of the shop's own pages in a new tab, so the current page
/// stays as it is (e.g. the cookie banner's "Más información").
Future<bool> openSitePageInNewTab(String path) =>
    urlOpener(Env.sitePage(path), webOnlyWindowName: '_blank');

/// Opens a page elsewhere (the shop's social profiles) in a new tab, or the
/// network's app on a phone.
Future<bool> openExternalPage(String url) =>
    urlOpener(Uri.parse(url), mode: LaunchMode.externalApplication);

/// Starts an email to [email] in the visitor's mail app.
Future<bool> openEmail(String email) => urlOpener(
  Uri(scheme: 'mailto', path: email),
  webOnlyWindowName: '_self',
);

/// Calls [phone], spaces dropped (`tel:600000000`), as the standalone
/// pages' footer (server/services/seo.ts).
Future<bool> openPhone(String phone) => urlOpener(
  Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'\s'), '')),
  webOnlyWindowName: '_self',
);
