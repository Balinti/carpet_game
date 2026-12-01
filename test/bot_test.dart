import 'package:carpet_game/assessment/assessment.dart';
import 'package:carpet_game/game/bot_player.dart';
import 'package:carpet_game/game/bot_solver.dart';
import 'package:carpet_game/game/game_state.dart';
import 'package:carpet_game/models/models.dart';
import 'package:carpet_game/screens/bot_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Store implements AssessmentStore {
  final List<AssessmentResult> saved = [];
  bool fail = false;
  @override
  Future<void> save(AssessmentResult r) async {
    if (fail) throw Exception('offline');
    saved.removeWhere((x) => x.id == r.id);
    saved.add(r);
  }

  @override
  Future<List<AssessmentResult>> all() async {
    if (fail) throw Exception('offline');
    return List.of(saved);
  }
}

void main() {
  test('a clockwise turn is the same as in the game', () {
    final t = CarpetTile.fromCode('x', 'rgby');
    expect(BotSolver.turn('rgby', 1), GameState.orient(t.rotateClockwise()));
    expect(BotSolver.turn('rgby', 3),
        GameState.orient(t.rotateCounterClockwise()));
  });

  for (final (size, boards) in [(2, 1), (3, 2), (4, 1), (5, 1), (6, 1)]) {
    test('the bot solves $size×$size (x$boards) in one go', () {
      for (var i = 0; i < 10; i++) {
        final g = GameState.newPractice(size, boards: boards);
        final rec = AssessmentRecorder()..startRound(size, boards: boards);
        g.recorder = rec;
        final plan = BotPlan.of(g, samples: 10)!;
        for (final (id, pos, turns) in plan.steps) {
          g.selectTile(g.currentPlayer.hand.firstWhere((t) => t.id == id));
          if (turns == 3) {
            g.rotateSelectedTileCounterClockwise();
          } else {
            for (var k = 0; k < turns; k++) {
              g.rotateSelectedTile();
            }
          }
          expect(g.placeTile(pos), isTrue);
        }
        g.confirmFinished();
        final m = rec.completeRound();
        expect(g.confirmedSolved, isTrue);
        expect(m.solved, isTrue);
        expect(m.switches, 0);
        expect(m.rotations, plan.rotations);
        expect(m.rotations, m.minRotations);
      }
    });
  }

  testWidgets('bot screen: same pieces as the player, then the report',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final g = GameState.newPractice(2);
    final rec = AssessmentRecorder()..startRound(2);
    g.recorder = rec;
    rec.completeRound();
    final player = rec.buildResult();
    await tester.pumpWidget(MaterialApp(
      home: BotScreen(
          player: player,
          pace: const Duration(milliseconds: 10),
          solvedPause: const Duration(milliseconds: 10)),
    ));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(BotReport), findsOneWidget);
    final report = tester.widget<BotReport>(find.byType(BotReport));
    expect(report.bot.rounds.single.solved, isTrue);
    expect(report.bot.rounds.single.deal, player.rounds.single.deal);
    expect(tester.takeException(), isNull);
  });

  testWidgets('6x6 on a phone: the solved board does not overflow',
      (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: BotScreen(
          rounds: [6],
          boards: [1],
          pace: Duration(milliseconds: 10),
          solvedPause: Duration(seconds: 3)),
    ));
    for (var i = 0; i < 150; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
    }
    expect(find.byType(BotReport), findsOneWidget);
  });

  testWidgets('leaving while the bot plays is safe', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: BotScreen()));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
  });

  group('reports are kept', () {
    AssessmentResult r(int day) => AssessmentResult(
        startedAt: DateTime.utc(2026, 12, day), rounds: const []);
    test('server down: the device copy stays and is sent later', () async {
      final local = _Store(), remote = _Store()..fail = true;
      final s = SyncedAssessmentStore('u', local: local, remote: remote);
      await expectLater(s.save(r(1)), throwsException);
      expect((await s.all()).single.userId, 'u');
      remote.fail = false;
      expect(await s.all(), hasLength(1));
      expect(remote.saved, hasLength(1));
    });
    test("newest first, without other players' results", () async {
      final local = _Store(), remote = _Store();
      await local.save(r(3).copyWith(userId: 'other'));
      await remote.save(r(1));
      await remote.save(r(2));
      final all =
          await SyncedAssessmentStore('u', local: local, remote: remote).all();
      expect(all.map((x) => x.startedAt.day), [2, 1]);
    });
  });
}
