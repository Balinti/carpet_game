// Debug entry point: the home screen without sign-in.
//   flutter run -t lib/debug_home_main.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/l10n.dart';
import 'main.dart';
import 'screens/home_screen.dart';

void main() {
  final provider = LocaleProvider();
  runApp(LocaleProviderScope(
    provider: provider,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      locale: provider.locale,
      supportedLocales: AppLanguage.values.map((l) => l.locale),
      localizationsDelegates: [
        AppLocalizationsDelegate(provider.language),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => Directionality(
          textDirection: provider.textDirection, child: child!),
      home: const HomeScreen(),
    ),
  ));
}
