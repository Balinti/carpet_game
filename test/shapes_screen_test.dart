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

  Future<GameState> open(WidgetTester tester, ShapeGoal goal,
      {int? exercise}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = GameState.newPractice(
        exercise != null ? shapeExercises[exercise].size : 3,
        deal: List.of(pieces));
    await tester.pumpWidget(MaterialApp(
      locale: AppLanguage.hebrew.locale,
      supportedLocales: AppLanguage.values.map((l) => l.locale),
      localizationsDelegates: const [
        AppLocalizationsDelegate(AppLanguage.hebrew),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: exercise != null
          ? ShapeChallengeScreen.exercise(exercise, game: game)
          : ShapeChallengeScreen(goal: goal, size: 3, game: game),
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

  /// Places pieces by their TRBL codes (rows of codes), any free piece.
  Future<void> fillCodes(
      WidgetTester tester, GameState game, List<String> rows) async {
    final used = <String>{};
    for (var r = 0; r < rows.length; r++) {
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
  }

  testWidgets('exercise 2: 3x3 with 2 rhombi clears and opens exercise 3',
      (tester) async {
    final game = await open(tester, ShapeGoal.rhombus, exercise: 1);
    expect(find.text('תרגיל 2 · ממלאים לוח 3×3 שיש בו 2 מעוינים'),
        findsOneWidget);
    await fillCodes(tester, game, ['rggb brgg byrr', 'ggbb gyyg rgyy', 'bggr yybg ybry']);
    game.confirmFinished();
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('כל הכבוד!'), findsOneWidget);
    expect(find.text('בנית 2 מעוינים'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('shape_next')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('תרגיל 3 · ממלאים לוח 4×4 שיש בו 3 מעוינים'),
        findsOneWidget);
  });

  testWidgets('exercise 2 with only 1 rhombus says 1 of 2', (tester) async {
    final game = await open(tester, ShapeGoal.rhombus, exercise: 1);
    await fillCodes(tester, game, ['ggrb gbyg ygbb', 'rybg yyyy brgy', 'brgr ybbr gygb']);
    game.confirmFinished();
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('כל הכבוד!'), findsNothing);
    expect(find.text('תרגיל 2 · הלוח נכון, אבל יש בו 1 מעוינים מתוך 2'),
        findsOneWidget);
  });

  testWidgets('exercise 4: 4x4 with 4 rhombi clears (last exercise)',
      (tester) async {
    final game = await open(tester, ShapeGoal.rhombus, exercise: 3);
    await fillCodes(tester, game, [
      'gyyr bgyy ygbg brgg',
      'yybr ybry bbbb gryb',
      'bryb rrrr bggr yrgg',
      'ybrg rbyb ggbb gbyg',
    ]);
    game.confirmFinished();
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('בנית 4 מעוינים'), findsOneWidget);
    expect(find.byKey(const ValueKey('shape_next')), findsNothing);
  });

  testWidgets('the example is hidden until asked for, and the ask is logged',
      (tester) async {
    final game = await open(tester, ShapeGoal.rhombus, exercise: 0);
    final events = <String>[];
    game.onTrack = (kind, data) => events.add(kind);
    expect(find.byKey(const ValueKey('shape_example')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('show_example')));
    await tester.pump();
    expect(find.byKey(const ValueKey('shape_example')), findsOneWidget);
    expect(events, contains('example'));
    await tester.pump(const Duration(seconds: 5));
    expect(find.byKey(const ValueKey('shape_example')), findsNothing);
  });
}
