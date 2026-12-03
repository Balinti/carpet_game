import 'package:carpet_game/game/game_state.dart';
import 'package:carpet_game/l10n/app_localizations.dart';
import 'package:carpet_game/models/models.dart';
import 'package:carpet_game/screens/shapes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a corner triangle built on 3x3 is recognized, 4x4 opens next',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final pieces = [
      for (var i = 0; i < CarpetTile.buildTileCodes.length; i++)
        CarpetTile.fromCode('build_$i', CarpetTile.buildTileCodes[i]),
    ];
    final game = GameState.newPractice(3, deal: pieces);
    await tester.pumpWidget(MaterialApp(
      locale: AppLanguage.hebrew.locale,
      supportedLocales: AppLanguage.values.map((l) => l.locale),
      localizationsDelegates: const [
        AppLocalizationsDelegate(AppLanguage.hebrew),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: ShapeChallengeScreen(
          goal: ShapeGoal.cornerTriangle, size: 3, game: game),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('משולש פינתי'), findsOneWidget);

    // Shemer's screenshot: yellow piece bottom-right, a large yellow
    // triangle above it and one to its left (piece, clockwise turns).
    void put(int i, int turns, int r, int c) {
      var t = pieces[i];
      for (var k = 0; k < turns; k++) {
        t = t.rotateClockwise();
      }
      expect(game.placeTileAt(t, BoardPosition(r, c)), isTrue);
    }

    put(0, 1, 1, 2); // ryyb
    await tester.pump();
    put(35, 2, 2, 1); // ryyb
    await tester.pump();
    expect(find.text('כל הכבוד!'), findsNothing);
    put(10, 0, 2, 2); // yyyy
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('כל הכבוד!'), findsOneWidget);
    expect(find.text('הבא: 4×4'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('shape_next')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('4×4'), findsOneWidget);
  });
}
