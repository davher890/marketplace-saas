import 'package:flutter/foundation.dart';

/// Compile-time configuration, injected with `--dart-define` or
/// `--dart-define-from-file=env.json` (see README "Run the app").
class Env {
  const Env._();

  /// Base URL of the API (e.g. `https://shop.xn--doagalleta-u9a.es`).
  /// Leave empty on web to use the same origin the app is served from.
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Page of the deployed website, e.g. `/privacidad` (the leading slash is
  /// optional): this same site on web, the site behind [apiBaseUrl]
  /// elsewhere (the API and the web app are one Cloudflare Worker).
  static Uri sitePage(String path) {
    final relative = path.startsWith('/') ? path.substring(1) : path;
    return apiBaseUrl.isEmpty
        ? Uri.base.resolve('/$relative')
        : Uri.parse('$apiBaseUrl/$relative');
  }

  /// The app only talks to the API. On the web it can be on the same origin;
  /// elsewhere its URL is needed.
  static bool get isConfigured => kIsWeb || apiBaseUrl.isNotEmpty;
}
