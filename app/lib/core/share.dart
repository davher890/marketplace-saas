import 'package:flutter/foundation.dart';

import 'env.dart';
import 'share/share_text_io.dart'
    if (dart.library.js_interop) 'share/share_text_web.dart'
    as platform;
import 'site_pages.dart';

/// Hands a text to the system share sheet; replaceable in tests.
typedef TextSharer = Future<void> Function(String text);

@visibleForTesting
TextSharer textSharer = platform.shareText;

/// Overrides [sharesThroughWhatsApp] in tests.
@visibleForTesting
bool? debugShareThroughWhatsApp;

/// Whether products are shared through WhatsApp (wa.me) rather than the
/// system share sheet: on the web, desktop or phone.
bool get sharesThroughWhatsApp => debugShareThroughWhatsApp ?? kIsWeb;

/// The product's public page, `<site>/product/<slug>`, as `productPath` in
/// server/services/seo.ts (the slug encoded like `encodeURIComponent`).
Uri productPageUrl(String slug) =>
    Env.sitePage('/product/${Uri.encodeComponent(slug)}');

/// What a visitor sends a friend: the product's name, then its link.
String productShareMessage({required String name, required String slug}) =>
    'Mira lo que he visto en Doña Galleta: $name\n${productPageUrl(slug)}';

/// WhatsApp's "send this text" link: it asks whom to send [message] to,
/// in WhatsApp Web on a computer or the app on a phone. Spaces as `%20`
/// rather than `+`, as WhatsApp expects.
Uri whatsAppShareUrl(String message) =>
    Uri.parse('https://wa.me/?text=${Uri.encodeComponent(message)}');

/// Shares a product: through WhatsApp on the web, the share sheet in the
/// Android app (WhatsApp is usually its first option there).
Future<void> shareProduct({required String name, required String slug}) async {
  final message = productShareMessage(name: name, slug: slug);
  if (sharesThroughWhatsApp) {
    await openExternalPage(whatsAppShareUrl(message).toString());
  } else {
    await textSharer(message);
  }
}
