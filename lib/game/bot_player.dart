import 'dart:async';

import '../models/models.dart';
import 'bot_solver.dart';
import 'game_state.dart';

/// What the bot decided before its first move.
class BotPlan {
  /// Piece id, square and clockwise quarter turns, in playing order.
  final List<(String, BoardPosition, int)> steps;

  /// Dead ends while thinking in the bot's order, and typically (median)
  /// when the pieces are tried in no particular order.
  final int deadEnds, deadEndsNoOrder;

  /// Of the one- and three-color pieces it used, how many it placed in the
  /// first half of its moves.
  final int simpleUsed, simpleEarly;

  const BotPlan(this.steps, this.deadEnds, this.deadEndsNoOrder,
      this.simpleUsed, this.simpleEarly);

  int get rotations => steps.fold(0, (s, e) => s + (e.$3 == 3 ? 1 : e.$3));

  /// Plans [g] (an untouched practice board). Of many boards that work, the
  /// one with the fewest rotations. Null when none was found.
  static BotPlan? of(GameState g, {int samples = 60, int? seed}) {
    final hand = List.of(g.currentPlayer.hand);
    BotPlan? best;
    final noOrder = _noOrder(g, hand, seed);
    for (var k = 0; k < samples; k++) {
      final p = _once(g, hand, seed == null ? null : seed + k, noOrder);
      if (p != null && (best == null || p.rotations < best.rotations)) best = p;
    }
    return best;
  }

  static int _noOrder(GameState g, List<CarpetTile> hand, int? seed) {
    final codes = [for (final t in hand) GameState.orient(t)];
    final n = <int>[];
    for (var k = 0; k < 15; k++) {
      final s = BotSolver(g.targetGridSize, codes,
          strategy: BotStrategy.random, seed: seed == null ? null : seed + k);
      s.solve(restarts: 4);
      n.add(s.deadEnds);
    }
    n.sort();
    return n[n.length ~/ 2];
  }

  static BotPlan? _once(
      GameState g, List<CarpetTile> hand, int? seed, int noOrder) {
    final left = List.of(hand);
    final steps = <(String, BoardPosition, int)>[];
    final codeOf = {for (final t in hand) t.id: GameState.orient(t)};
    var dead = 0;
    final n = g.targetGridSize;
    for (var b = 0; b < g.boards; b++) {
      final s = BotSolver(n, [for (final t in left) codeOf[t.id]!], seed: seed);
      final sol = s.solve();
      if (sol == null) return null;
      dead += sol.deadEnds;
      for (final c in sol.cells) {
        steps.add((
          left[c.piece].id,
          BoardPosition(c.row, c.col + b * (n + 1)),
          c.turns
        ));
      }
      final used = {for (final c in sol.cells) left[c.piece].id};
      left.removeWhere((t) => used.contains(t.id));
    }
    bool simple((String, BoardPosition, int) e) =>
        BotSolver.largest(codeOf[e.$1]!) >= 3;
    return BotPlan(steps, dead, noOrder, steps.where(simple).length,
        steps.take((steps.length + 1) ~/ 2).where(simple).length);
  }
}

/// Plays a plan on a real GameState, one visible action at a time: pick,
/// rotate, place, and at the end "I finished".
class BotPlayer {
  final GameState game;
  final BotPlan plan;

  /// Wait between actions; read before each one so it can change.
  final Duration Function() pace;
  Timer? _timer;
  bool _stopped = false;

  BotPlayer(this.game, this.plan, {required this.pace});

  late final Iterator<void Function()> _actions = _all().iterator;

  Iterable<void Function()> _all() sync* {
    for (final (id, pos, turns) in plan.steps) {
      yield () => game
          .selectTile(game.currentPlayer.hand.firstWhere((t) => t.id == id));
      if (turns == 3) {
        yield game.rotateSelectedTileCounterClockwise;
      } else {
        for (var k = 0; k < turns; k++) {
          yield game.rotateSelectedTile;
        }
      }
      yield () => game.placeTile(pos);
    }
    yield game.confirmFinished;
  }

  void start() => _next();

  void _next() {
    if (_stopped) return;
    _timer = Timer(pace(), () {
      if (_stopped || !_actions.moveNext()) return;
      _actions.current();
      _next();
    });
  }

  void stop() {
    _stopped = true;
    _timer?.cancel();
  }
}
