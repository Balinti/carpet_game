import 'dart:math' as math;

/// Which pieces the bot likes to use first.
enum BotStrategy {
  /// No preference (random order).
  random,

  /// One-color and three-color pieces first, starting from the border
  /// (Shemer / Edoe): they fit in few places, mixed pieces are kept.
  simpleFirst,

  /// The other way round: pieces with many colors first.
  mixedFirst,

  /// One-color and three-color pieces on the border, mixed ones inside.
  simpleOnBorder,

  /// The other way round: mixed pieces on the border.
  mixedOnBorder,
}

/// One piece on the finished board.
class BotCell {
  /// Index in the dealt pieces and clockwise quarter turns (0-3).
  final int piece, turns;
  final int row, col;
  const BotCell(this.row, this.col, this.piece, this.turns);

  /// Presses of a rotate button (three clockwise = one the other way).
  int get rotations => turns == 3 ? 1 : turns;
}

class BotSolution {
  /// In the order the bot places them.
  final List<BotCell> cells;

  /// Pieces tried and dead ends met while thinking.
  final int tries, deadEnds;
  const BotSolution(this.cells, this.tries, this.deadEnds);

  int get rotations => cells.fold(0, (s, c) => s + c.rotations);
}

/// Finds a board where all touching edges match. Pure logic, no Flutter.
///
/// Pieces are "TRBL" strings of color letters (see GameState.orient).
class BotSolver {
  final int size;
  final List<String> pieces;
  final BotStrategy strategy;
  final math.Random _rnd;

  /// Squares in the order they are filled.
  final List<(int, int)> order;

  /// Tries before starting over with another random order.
  final int tryLimit;

  BotSolver(this.size, this.pieces,
      {this.strategy = BotStrategy.simpleFirst,
      int? seed,
      bool edgesFirst = false,
      this.tryLimit = 60000})
      : _rnd = math.Random(seed),
        order = edgesFirst ? rings(size) : rows(size);

  int tries = 0, deadEnds = 0;
  int _left = 0;

  /// Null only when no board was found within [restarts].
  BotSolution? solve({int restarts = 200}) {
    for (var k = 0; k < restarts; k++) {
      final found = _attempt();
      if (found != null) return BotSolution(found, tries, deadEnds);
    }
    return null;
  }

  List<BotCell>? _attempt() {
    _left = tryLimit;
    final noise = [for (final _ in pieces) _rnd.nextDouble()];
    double rank(int i) => switch (strategy) {
          BotStrategy.random => noise[i],
          BotStrategy.simpleFirst => noise[i] - 10.0 * largest(pieces[i]),
          BotStrategy.mixedFirst => noise[i] + 10.0 * largest(pieces[i]),
          BotStrategy.simpleOnBorder => noise[i] - 10.0 * largest(pieces[i]),
          BotStrategy.mixedOnBorder => noise[i] + 10.0 * largest(pieces[i]),
        };
    final pick = [for (var i = 0; i < pieces.length; i++) i]
      ..sort((a, b) => rank(a).compareTo(rank(b)));
    final inside = strategy == BotStrategy.simpleOnBorder ||
            strategy == BotStrategy.mixedOnBorder
        ? pick.reversed.toList()
        : pick;
    final board = List.generate(size, (_) => List<String?>.filled(size, null));
    final used = List<bool>.filled(pieces.length, false);
    final out = <BotCell>[];

    bool fits(String p, int r, int c) {
      final u = r > 0 ? board[r - 1][c] : null;
      if (u != null && u[2] != p[0]) return false;
      final l = c > 0 ? board[r][c - 1] : null;
      if (l != null && l[1] != p[3]) return false;
      final d = r + 1 < size ? board[r + 1][c] : null;
      if (d != null && d[0] != p[2]) return false;
      final g = c + 1 < size ? board[r][c + 1] : null;
      if (g != null && g[3] != p[1]) return false;
      return true;
    }

    bool step(int n) {
      if (n == order.length) return true;
      final (r, c) = order[n];
      final border = r == 0 || c == 0 || r == size - 1 || c == size - 1;
      for (final i in border ? pick : inside) {
        if (used[i]) continue;
        for (final turns in const [0, 1, 3, 2]) {
          if (_left-- <= 0) return false;
          tries++;
          final p = turn(pieces[i], turns);
          // The same look again (one-color pieces): nothing new to try.
          if (turns != 0 && p == pieces[i]) continue;
          if (!fits(p, r, c)) continue;
          used[i] = true;
          board[r][c] = p;
          out.add(BotCell(r, c, i, turns));
          if (step(n + 1)) return true;
          deadEnds++;
          out.removeLast();
          board[r][c] = null;
          used[i] = false;
          if (_left <= 0) return false;
        }
      }
      return false;
    }

    return step(0) ? out : null;
  }

  static List<(int, int)> rows(int n) => [
        for (var r = 0; r < n; r++)
          for (var c = 0; c < n; c++) (r, c)
      ];

  /// The border clockwise, then the ring inside it, and so on.
  static List<(int, int)> rings(int n) {
    final out = <(int, int)>[];
    for (var k = 0; k < (n + 1) ~/ 2; k++) {
      final e = n - 1 - k;
      if (k == e) {
        out.add((k, k));
        continue;
      }
      for (var c = k; c < e; c++) out.add((k, c));
      for (var r = k; r < e; r++) out.add((r, e));
      for (var c = e; c > k; c--) out.add((e, c));
      for (var r = e; r > k; r--) out.add((r, k));
    }
    return out;
  }

  /// [piece] after [turns] clockwise quarter turns (top gets left, ...).
  static String turn(String p, int turns) {
    final k = turns % 4;
    return k == 0 ? p : p.substring(4 - k) + p.substring(0, 4 - k);
  }

  /// Colors on the piece: 1 = one color ... 4.
  static int colors(String p) => p.split('').toSet().length;

  /// Most squares of one color on the piece: 4 = one color, 3, 2, 1.
  static int largest(String p) {
    final n = <String, int>{};
    for (final c in p.split('')) {
      n[c] = (n[c] ?? 0) + 1;
    }
    return n.values.reduce(math.max);
  }
}
