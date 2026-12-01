// Debug entry point: the bot without signing in.
//   flutter run -t lib/debug_bot_main.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/app_localizations.dart';
import 'screens/bot_screen.dart';

void main() => runApp(const _App());

class _App extends StatelessWidget {
  const _App();
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(useMaterial3: true),
        locale: AppLanguage.hebrew.locale,
        supportedLocales: AppLanguage.values.map((l) => l.locale),
        localizationsDelegates: const [
          AppLocalizationsDelegate(AppLanguage.hebrew),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const BotScreen())),
                child: const Text('BOT'),
              ),
            ),
          ),
        ),
      );
}
