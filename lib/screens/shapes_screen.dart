import 'dart:async';

import 'package:flutter/material.dart';

import '../game/color_shapes.dart';
import '../game/game_state.dart';
import '../l10n/l10n.dart';
import '../models/models.dart';
import '../widgets/tile_widget.dart';
import 'game_screen.dart';

/// Shemer's shapes section: fill the whole board (every edge matching) with
/// one shape somewhere on it, first on 3×3, then on bigger boards. The game recognizes it wherever it is,
/// turned or mirrored (see game/color_shapes.dart).
enum ShapeGoal {
  rhombus('Rhombus', 'Rombo', 'מעוין',
      {ColorShape.fullRhombus, ColorShape.triangleRhombus},
      ColorShape.fullRhombus),
  rectangle('Rectangle', 'Rectángulo', 'מלבן', {ColorShape.rectangle},
      ColorShape.rectangle),
  cornerTriangle('Corner triangle', 'Triángulo de esquina', 'משולש פינתי',
      {ColorShape.cornerTriangle}, ColorShape.cornerTriangle),
  sideTriangle('Side triangle', 'Triángulo lateral', 'משולש צדדי',
      {ColorShape.sideTriangle}, ColorShape.sideTriangle);

  final String en, es, he;

  /// Any of these counts as the goal.
  final Set<ColorShape> accepts;

  /// Drawn on the card and above the board.
  final ColorShape picture;

  const ShapeGoal(this.en, this.es, this.he, this.accepts, this.picture);

  String name(AppLanguage l) => switch (l) {
        AppLanguage.english => en,
        AppLanguage.spanish => es,
        AppLanguage.hebrew => he,
      };

  static const colors = {
    ShapeGoal.rhombus: TileColor.blue,
    ShapeGoal.rectangle: TileColor.green,
    ShapeGoal.cornerTriangle: TileColor.yellow,
    ShapeGoal.sideTriangle: TileColor.red,
  };
}

String _t(AppLanguage l, String en, String es, String he) => switch (l) {
      AppLanguage.english => en,
      AppLanguage.spanish => es,
      AppLanguage.hebrew => he,
    };

/// The shape drawn by itself: its triangles in [color], the rest of the
/// pieces it touches faint.
class ShapePicture extends StatelessWidget {
  final ColorShape shape;
  final TileColor color;
  final double size;
  const ShapePicture(
      {super.key, required this.shape, required this.color, this.size = 64});

  @override
  Widget build(BuildContext context) => SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _PicturePainter(shape, color)));
}

class _PicturePainter extends CustomPainter {
  final ColorShape shape;
  final TileColor color;
  _PicturePainter(this.shape, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final cells = shape.cells;
    final rows = cells.map((t) => t.$1).reduce((a, b) => a > b ? a : b) + 1;
    final cols = cells.map((t) => t.$2).reduce((a, b) => a > b ? a : b) + 1;
    final n = rows > cols ? rows : cols;
    final cell = size.width / n;
    final dx = (n - cols) * cell / 2, dy = (n - rows) * cell / 2;
    final on = Paint()..color = color.toColor();
    final off = Paint()..color = Colors.white.withOpacity(0.18);
    final line = Paint()
      ..color = Colors.black26
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final pieces = {for (final (r, c, _) in cells) (r, c)};
    for (final (r, c) in pieces) {
      final x = dx + c * cell, y = dy + r * cell;
      final corners = [
        Offset(x, y),
        Offset(x + cell, y),
        Offset(x + cell, y + cell),
        Offset(x, y + cell),
      ];
      final mid = Offset(x + cell / 2, y + cell / 2);
      for (var s = 0; s < 4; s++) {
        final p = Path()
          ..moveTo(mid.dx, mid.dy)
          ..lineTo(corners[s].dx, corners[s].dy)
          ..lineTo(corners[(s + 1) % 4].dx, corners[(s + 1) % 4].dy)
          ..close();
        canvas.drawPath(p, cells.contains((r, c, s)) ? on : off);
        canvas.drawPath(p, line);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PicturePainter old) =>
      old.shape != shape || old.color != color;
}

/// Draws the outline of each shape: every triangle edge whose neighbor
/// triangle is not part of it.
class ShapeOutlinePainter extends CustomPainter {
  final List<FoundShape> found;
  final double cell;
  ShapeOutlinePainter(this.found, this.cell);

  @override
  void paint(Canvas canvas, Size size) {
    for (final f in found) {
      final path = Path();
      for (final (r, c, s) in f.triangles) {
        final o = Offset((c + .5) * cell, (r + .5) * cell);
        final corners = [
          Offset(c * cell, r * cell),
          Offset((c + 1) * cell, r * cell),
          Offset((c + 1) * cell, (r + 1) * cell),
          Offset(c * cell, (r + 1) * cell),
        ];
        final a = corners[s], b = corners[(s + 1) % 4];
        final (dr, dc) = switch (s) {
          0 => (-1, 0),
          1 => (0, 1),
          2 => (1, 0),
          _ => (0, -1),
        };
        void edge(Offset p, Offset q, (int, int, int) other) {
          if (f.triangles.contains(other)) return;
          path
            ..moveTo(p.dx, p.dy)
            ..lineTo(q.dx, q.dy);
        }

        edge(a, b, (r + dr, c + dc, (s + 2) % 4));
        edge(o, a, (r, c, (s + 3) % 4));
        edge(o, b, (r, c, (s + 1) % 4));
      }
      canvas.drawPath(
          path,
          Paint()
            ..color = Colors.black54
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 8);
      canvas.drawPath(
          path,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 4);
    }
  }

  @override
  bool shouldRepaint(covariant ShapeOutlinePainter old) =>
      old.found != found || old.cell != cell;
}

/// One shape on one board size: the regular board and Builder, with the
/// goal on top. Cleared when the board is full, every edge matches, and the
/// shape is somewhere on it; then it is outlined and the next size opens.
class ShapeChallengeScreen extends StatefulWidget {
  final ShapeGoal goal;
  final int size;

  /// Tests pass their own game; otherwise a fresh practice board.
  final GameState? game;
  const ShapeChallengeScreen(
      {super.key, required this.goal, required this.size, this.game});

  @override
  State<ShapeChallengeScreen> createState() => _ShapeChallengeScreenState();
}

class _ShapeChallengeScreenState extends State<ShapeChallengeScreen> {
  late final GameState _game = widget.game ?? GameState.newPractice(widget.size);
  bool _done = false;

  /// "I finished" on a right board without the shape: the frame stays red
  /// and the goal line says so, until the board changes.
  bool _missing = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _game.addListener(_onChange);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _game.removeListener(_onChange);
    _game.dispose();
    super.dispose();
  }

  void _onChange() {
    if (_missing && !_game.confirmedSolved) setState(() => _missing = false);
  }

  List<FoundShape> _hits() => ColorShapes.find(Map.of(_game.board))
      .where((f) => widget.goal.accepts.contains(f.shape))
      .toList();

  /// Full board, every edge matching, "I finished", and the shape is on it
  /// (Shemer: the challenge is the full board plus the shape).
  void _onSolved() {
    if (_done) return;
    final board = Map.of(_game.board);
    final hits = _hits();
    if (hits.isEmpty) return;
    _done = true;
    _timer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => _ShapeFound(
              goal: widget.goal, size: widget.size, board: board, hits: hits),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = AppLocalizations.of(context).language;
    final n = '${widget.size}×${widget.size}';
    final g = widget.goal;
    return GameScreen(
      mode: GameMode.regularFlow,
      practiceGridSize: widget.size,
      gameState: _game,
      showRestart: true,
      onSolved: _onSolved,
      extraGoal: () => _hits().isNotEmpty,
      onGoalMissed: () => setState(() => _missing = true),
      header: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          ShapePicture(
              shape: g.picture, color: ShapeGoal.colors[g]!, size: 44),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              _missing
                  ? _t(
                      lang,
                      'The board is right, but there is no ${g.en.toLowerCase()} on it',
                      'El tablero está bien, pero no hay ${g.es.toLowerCase()}',
                      'הלוח נכון, אבל אין בו ${g.he}')
                  : _t(
                      lang,
                      'Fill the $n board with a ${g.en.toLowerCase()} in it',
                      'Llena el tablero $n con un ${g.es.toLowerCase()}',
                      'ממלאים לוח $n שיש בו ${g.he}'),
              key: const ValueKey('shape_goal_text'),
              style: TextStyle(
                  color: _missing ? Colors.redAccent : Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800),
            ),
          ),
        ]),
      ),
    );
  }
}

class _ShapeFound extends StatelessWidget {
  final ShapeGoal goal;
  final int size;
  final Map<BoardPosition, CarpetTile> board;
  final List<FoundShape> hits;
  const _ShapeFound(
      {required this.goal,
      required this.size,
      required this.board,
      required this.hits});

  @override
  Widget build(BuildContext context) {
    final lang = AppLocalizations.of(context).language;
    final next = size < 6 ? size + 1 : null;
    return Scaffold(
      backgroundColor: const Color(0xFF15172F),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(_t(lang, 'Well done!', '¡Muy bien!', 'כל הכבוד!'),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(
                  _t(lang, 'You built a ${goal.en.toLowerCase()}',
                      'Formaste un ${goal.es.toLowerCase()}',
                      'בנית ${goal.he}'),
                  style: const TextStyle(color: Colors.white70, fontSize: 20)),
              const SizedBox(height: 20),
              LayoutBuilder(builder: (context, box) {
                final side = box.maxWidth.clamp(0.0, 380.0);
                final cell = side / size;
                return Directionality(
                  textDirection: TextDirection.ltr,
                  child: SizedBox(
                    width: side,
                    height: side,
                    child: Stack(children: [
                      for (var r = 0; r < size; r++)
                        for (var c = 0; c < size; c++)
                          Positioned(
                            left: c * cell + 3,
                            top: r * cell + 3,
                            child: Container(
                              width: cell - 6,
                              height: cell - 6,
                              decoration: BoxDecoration(
                                color: Colors.white10,
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                      for (final e in board.entries)
                        Positioned(
                          left: e.key.col * cell,
                          top: e.key.row * cell,
                          child: TileWidget(tile: e.value, size: cell),
                        ),
                      Positioned.fill(
                          child: CustomPaint(
                              painter: ShapeOutlinePainter(hits, cell))),
                    ]),
                  ),
                );
              }),
              const SizedBox(height: 28),
              if (next != null)
                FilledButton(
                  key: const ValueKey('shape_next'),
                  style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 28, vertical: 14)),
                  onPressed: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              ShapeChallengeScreen(goal: goal, size: next))),
                  child: Text(
                      _t(lang, 'Next: $next×$next', 'Siguiente: $next×$next',
                          'הבא: $next×$next'),
                      style: const TextStyle(fontSize: 20)),
                ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.maybePop(context),
                child: Text(_t(lang, 'Back', 'Volver', 'חזרה'),
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 18)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
