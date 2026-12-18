import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/analytics/cookie_consent.dart';
import 'core/auth.dart';
import 'core/env.dart';
import 'core/locale.dart';
import 'core/push_notifications.dart';
import 'core/router.dart';
import 'core/theme.dart';
import 'core/url/url_fragment.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy(); // Clean web URLs (/product/x instead of /#/product/x).
  // Pages opened with context.push (a product from a grid or the cart, an
  // order) show their own address, like the ones opened with context.go:
  // otherwise the bar kept the previous page, so copying it or reloading lost
  // the product, and analytics counted the visit on the page before.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  await initializeDateFormatting('es_ES');

  if (!Env.isConfigured) {
    runApp(const _MissingConfigApp());
    return;
  }

  // The session: the one an email link brings, or the stored one.
  final store = SecureSessionStore();
  var session = await store.read();
  final link = AuthLink.fromUrl(Uri.base);
  if (link != null) {
    clearUrlFragment();
    if (link.session != null) {
      session = link.session;
      await store.write(session);
    }
  }

  // `/?cookies` (the standalone pages' "Cookies" link) opens the cookie
  // banner; the parameter is then dropped from the address bar.
  final cookiesLink = Uri.base.queryParameters.containsKey('cookies');
  if (cookiesLink) clearUrlQueryParameter('cookies');

  final pushEnabled = await initPushNotifications();
  runApp(
    ProviderScope(
      overrides: [
        pushEnabledProvider.overrideWithValue(pushEnabled),
        sessionStoreProvider.overrideWithValue(store),
        initialSessionProvider.overrideWithValue(session),
        authLinkProvider.overrideWithValue(link),
        cookiesLinkProvider.overrideWithValue(cookiesLink),
      ],
      child: const DonaGalletaApp(),
    ),
  );
  if (link != null) _announce(link);
}

/// Tells the user what the email link they opened did.
void _announce(AuthLink link) {
  final message = link.error != null
      ? 'El enlace no es válido o ha caducado. Pide uno nuevo.'
      : link.type == 'signup'
      ? 'Tu cuenta está confirmada. ¡Bienvenida a Doña Galleta!'
      : null;
  if (message == null) return;
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(content: Text(message)),
    ),
  );
}

class DonaGalletaApp extends ConsumerWidget {
  const DonaGalletaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(pushRegistrationProvider);
    return MaterialApp.router(
      title: 'Doña Galleta',
      scaffoldMessengerKey: scaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: appLocale,
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      routerConfig: ref.watch(routerProvider),
      // The cookie banner floats over every page until the visitor chooses.
      builder: (context, child) =>
          Stack(children: [child ?? const SizedBox(), const CookieBanner()]),
    );
  }
}

/// Shown when the app was built without API_BASE_URL (outside the web).
class _MissingConfigApp extends StatelessWidget {
  const _MissingConfigApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Missing configuration.\n\n'
              'Run with: flutter run --dart-define-from-file=env.json\n'
              '(create env.json with API_BASE_URL, the URL of the API)',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
