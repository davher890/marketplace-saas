import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// The shop speaks Spanish, Flutter's own texts included (the menu to copy
/// selected text, dialogs, tooltips, pickers), whatever the browser's
/// language.
const appLocale = Locale('es', 'ES');

const appSupportedLocales = [appLocale];

const appLocalizationsDelegates = <LocalizationsDelegate<Object?>>[
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];
