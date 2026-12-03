import 'package:carpet_game/game/game_state.dart';
import 'package:carpet_game/l10n/app_localizations.dart';
import 'package:carpet_game/models/models.dart';
import 'package:carpet_game/screens/shapes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

// Shemer: the challenge is the full board (every edge matching) AND the
// shape on it.
void main() {
  final pieces = [
    for (var i = 0; i < CarpetTile.buildTileCodes.length; i++)
      CarpetTile.fromCode('build_$i', CarpetTile.buildTileCodes[i]),
  ];

  Future<GameState> open(WidgetTester tester, ShapeGoal goal) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = GameState.newPractice(3, deal: List.of(pieces));
    await tester.pumpWidget(MaterialApp(
      locale: AppLanguage.hebrew.locale,
      supportedLocales: AppLanguage.values.map((l) => l.locale),
      localizationsDelegates: const [
        AppLocalizationsDelegate(AppLanguage.hebrew),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: ShapeChallengeScreen(goal: goal, size: 3, game: game),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    return game;
  }

  /// (row, col, piece, clockwise turns): a full 3x3 with every edge matching.
  Future<void> fill(WidgetTester tester, GameState game,
      List<(int, int, int, int)> moves) async {
    for (final (r, c, i, turns) in moves) {
      var t = pieces[i];
      for (var k = 0; k < turns; k++) {
        t = t.rotateClockwise();
      }
      expect(game.placeTileAt(t, BoardPosition(r, c)), isTrue);
      await tester.pump();
    }
    expect(game.isSolved, isTrue);
  }

  testWidgets('full matching board with a corner triangle clears, 4x4 next',
      (tester) async {
    final game = await open(tester, ShapeGoal.cornerTriangle);
    expect(find.textContaining('משולש פינתי'), findsOneWidget);
    // Yellow corner triangle in the bottom-left corner.
    await fill(tester, game, const [
      (0, 0, 6, 0), (0, 1, 29, 0), (0, 2, 20, 0), //
      (1, 0, 0, 2), (1, 1, 12, 2), (1, 2, 31, 3),
      (2, 0, 10, 0), (2, 1, 35, 3), (2, 2, 22, 2),
    ]);
    // Full is not enough: nothing happens before "I finished".
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('כל הכבוד!'), findsNothing);
    game.confirmFinished();
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('כל הכבוד!'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('shape_next')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('4×4'), findsOneWidget);
  });

  testWidgets('full matching board without the shape does not clear',
      (tester) async {
    final game = await open(tester, ShapeGoal.cornerTriangle);
    // A right board, but its shape is a rhombus, not a corner triangle.
    await fill(tester, game, const [
      (0, 0, 32, 1), (0, 1, 11, 2), (0, 2, 15, 1), //
      (1, 0, 20, 2), (1, 1, 10, 0), (1, 2, 3, 2),
      (2, 0, 23, 2), (2, 1, 1, 0), (2, 2, 14, 0),
    ]);
    game.confirmFinished();
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('כל הכבוד!'), findsNothing);
    expect(find.text('הלוח נכון, אבל אין בו משולש פינתי'), findsOneWidget);
  });

  testWidgets("Shemer's red blob is not a side triangle: no green, no win",
      (tester) async {
    final game = await open(tester, ShapeGoal.sideTriangle);
    // Shemer's screenshot, 3 Dec 2026: red piece in the middle with red
    // spilling into the bottom row. The board matches, but it is no
    // triangle, and it used to turn green.
    const rows = ['byyy rgry gyyg', 'yrrb rrrr ybrr', 'rgbb rbrg rbbb'];
    final used = <String>{};
    for (var r = 0; r < 3; r++) {
      for (final (c, code) in rows[r].split(' ').indexed) {
        CarpetTile? hit;
        for (final p in pieces.where((p) => !used.contains(p.id))) {
          var t = p;
          for (var k = 0; k < 4 && hit == null; k++) {
            if (GameState.orient(t) == code) hit = t;
            t = t.rotateClockwise();
          }
          if (hit != null) break;
        }
        used.add(hit!.id);
        expect(game.placeTileAt(hit, BoardPosition(r, c)), isTrue);
      }
    }
    await tester.pump();
    expect(game.isSolved, isTrue);
    game.confirmFinished();
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('כל הכבוד!'), findsNothing);
    expect(find.text('הלוח נכון, אבל אין בו משולש צדדי'), findsOneWidget);
  });
}
