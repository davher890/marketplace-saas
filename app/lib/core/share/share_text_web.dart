/// Not used on the web: products are shared through wa.me there
/// (see `shareProduct` in core/share.dart).
Future<void> shareText(String text) async =>
    throw UnsupportedError('The share sheet is only used in the app');
