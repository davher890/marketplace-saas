import 'package:web/web.dart' as web;

/// Drops `#access_token=...` from the address bar and history, so the tokens
/// aren't left in the URL (bookmarks, screenshots, the back button).
void clearUrlFragment() {
  final location = web.window.location;
  web.window.history.replaceState(
    null,
    '',
    '${location.pathname}${location.search}',
  );
}

/// Drops the [name] query parameter (e.g. `?cookies`) from the address bar,
/// in place: no reload and no new history entry, so reloading or sharing the
/// page doesn't trigger it again.
void clearUrlQueryParameter(String name) {
  final location = web.window.location;
  final url = Uri.parse(location.href);
  if (!url.queryParameters.containsKey(name)) return;
  final query = Map.of(url.queryParametersAll)..remove(name);
  final search = query.isEmpty ? '' : '?${Uri(queryParameters: query).query}';
  web.window.history.replaceState(
    null,
    '',
    '${location.pathname}$search${location.hash}',
  );
}
