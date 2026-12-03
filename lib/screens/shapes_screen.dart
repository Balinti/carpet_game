import 'dart:async';

import 'package:flutter/material.dart';

import '../game/color_shapes.dart';
import '../game/game_state.dart';
import '../l10n/l10n.dart';
import '../models/models.dart';
import '../widgets/tile_widget.dart';
import 'game_screen.dart';
import '../telemetry.dart';

/// Shemer's shapes section: fill the whole board (every edge matching) with
/// one shape somewhere on it, first on 3×3, then on bigger boards. The game recognizes it wherever it is,
/// turned or mirrored (see game/color_shapes.dart).
enum ShapeGoal {
  rhombus('Rhombus', 'Rombo', 'מעוין', 'מעוינים',
      {ColorShape.fullRhombus, ColorShape.triangleRhombus},
      ColorShape.fullRhombus),
  rectangle('Rectangle', 'Rectángulo', 'מלבן', 'מלבנים',
      {ColorShape.rectangle},
      ColorShape.rectangle),
  cornerTriangle(
      'Corner triangle', 'Triángulo de esquina', 'משולש פינתי', 'משולשים פינתיים',
      {ColorShape.cornerTriangle}, ColorShape.cornerTriangle),
  sideTriangle(
      'Side triangle', 'Triángulo lateral', 'משולש צדדי', 'משולשים צדדיים',
      {ColorShape.sideTriangle}, ColorShape.sideTriangle);

  final String en, es, he, hePlural;

  /// Any of these counts as the goal.
  final Set<ColorShape> accepts;

  /// Drawn on the card and above the board.
  final ColorShape picture;

  const ShapeGoal(
      this.en, this.es, this.he, this.hePlural, this.accepts, this.picture);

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

/// Shemer's numbered exercises (3 Dec 2026): exercise N is N separate 3×3
/// boards side by side from the one 36-piece bank, every board full with
/// every edge matching and a rhombus ("ריבוע" = מעוין) on each. More boards
/// leave fewer pieces to choose from, so it gets harder; 4 boards use every
/// piece (all four checked by search).
class ShapeExercise {
  final int size;
  final ShapeGoal goal;
  final int boards;
  const ShapeExercise(this.size, this.goal, this.boards);
}

const shapeExercises = [
  ShapeExercise(3, ShapeGoal.rhombus, 1),
  ShapeExercise(3, ShapeGoal.rhombus, 2),
  ShapeExercise(3, ShapeGoal.rhombus, 3),
  ShapeExercise(3, ShapeGoal.rhombus, 4),
];

/// "2 rhombi", "1 rhombus" (he / en / es).
String shapeCount(AppLanguage l, ShapeGoal g, int n) => n == 1
    ? _t(l, 'a ${g.en.toLowerCase()}', 'un ${g.es.toLowerCase()}', g.he)
    : _t(l, '$n ${g.en.toLowerCase()}s', '$n ${g.es.toLowerCase()}s',
        '$n ${g.hePlural}');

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

  /// Separate boards side by side; each needs the shape.
  final int boards;

  /// Index in [shapeExercises] when playing the numbered exercises; then
  /// "next" opens the next exercise instead of the next size.
  final int? exercise;

  /// Tests pass their own game; otherwise a fresh practice board.
  final GameState? game;
  const ShapeChallengeScreen(
      {super.key,
      required this.goal,
      required this.size,
      this.boards = 1,
      this.exercise,
      this.game});

  ShapeChallengeScreen.exercise(int i, {Key? key, GameState? game})
      : this(
            key: key,
            goal: shapeExercises[i].goal,
            size: shapeExercises[i].size,
            boards: shapeExercises[i].boards,
            exercise: i,
            game: game);

  @override
  State<ShapeChallengeScreen> createState() => _ShapeChallengeScreenState();
}

class _ShapeChallengeScreenState extends State<ShapeChallengeScreen> {
  late final GameState _game =
      widget.game ?? GameState.newPractice(widget.size, boards: widget.boards);
  bool _done = false;

  /// "I finished" on a right board without the shape: the frame stays red
  /// and the goal line says so, until the board changes.
  bool _missing = false;
  Timer? _timer;

  /// The example shape is hidden; a tap shows it for a few seconds and
  /// is recorded (Shemer: only if the player doesn't remember).
  bool _showExample = false;
  int _examples = 0;
  Timer? _exampleTimer;

  void _revealExample() {
    _examples++;
    final data = {
      'shape': widget.goal.name,
      'size': widget.size,
      'boards': widget.boards,
      if (widget.exercise != null) 'exercise': widget.exercise! + 1,
      'n': _examples,
    };
    _game.recordExampleShown(data);
    Telemetry.log('shape_example', data);
    _exampleTimer?.cancel();
    setState(() => _showExample = true);
    _exampleTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _showExample = false);
    });
  }

  @override
  void initState() {
    super.initState();
    _game.addListener(_onChange);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _exampleTimer?.cancel();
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

  /// Boards (0-based) that have the shape; board b holds columns
  /// b*(size+1) .. b*(size+1)+size-1.
  Set<int> _boardsDone() => {
        for (final f in _hits())
          for (final p in f.positions) p.col ~/ (widget.size + 1)
      };

  /// Full board, every edge matching, "I finished", and the shape is on it
  /// (Shemer: the challenge is the full board plus the shape).
  void _onSolved() {
    if (_done) return;
    final board = Map.of(_game.board);
    final hits = _hits();
    if (_boardsDone().length < widget.boards) return;
    _done = true;
    _timer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => _ShapeFound(
              goal: widget.goal,
              size: widget.size,
              boards: widget.boards,
              exercise: widget.exercise,
              board: board,
              hits: hits),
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
      extraGoal: () => _boardsDone().length >= widget.boards,
      onGoalMissed: () => setState(() => _missing = true),
      header: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (_showExample)
            ShapePicture(
                key: const ValueKey('shape_example'),
                shape: g.picture,
                color: ShapeGoal.colors[g]!,
                size: 44)
          else
            IconButton(
              key: const ValueKey('show_example'),
              tooltip: _t(lang, 'Show an example', 'Ver un ejemplo',
                  'להראות דוגמה'),
              icon: const Icon(Icons.lightbulb_outline_rounded,
                  color: Colors.white70, size: 30),
              onPressed: _revealExample,
            ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              (widget.exercise == null
                      ? ''
                      : _t(lang, 'Exercise ${widget.exercise! + 1} · ',
                          'Ejercicio ${widget.exercise! + 1} · ',
                          'תרגיל ${widget.exercise! + 1} · ')) +
                  (!_missing
                      ? widget.boards == 1
                          ? _t(
                              lang,
                              'Fill the $n board with a ${g.en.toLowerCase()} in it',
                              'Llena el tablero $n con un ${g.es.toLowerCase()}',
                              'ממלאים לוח $n שיש בו ${g.he}')
                          : _t(
                              lang,
                              'Fill ${widget.boards} $n boards, a ${g.en.toLowerCase()} on each',
                              'Llena ${widget.boards} tableros $n, un ${g.es.toLowerCase()} en cada uno',
                              'ממלאים ${widget.boards} לוחות $n, ובכל לוח ${g.he}')
                      : widget.boards == 1
                          ? _t(
                              lang,
                              'The board is right, but there is no ${g.en.toLowerCase()} on it',
                              'El tablero está bien, pero no hay ${g.es.toLowerCase()}',
                              'הלוח נכון, אבל אין בו ${g.he}')
                          : _t(
                              lang,
                              'The boards are right, but only ${_boardsDone().length} of ${widget.boards} have a ${g.en.toLowerCase()}',
                              'Los tableros están bien, pero solo ${_boardsDone().length} de ${widget.boards} tienen ${g.es.toLowerCase()}',
                              'הלוחות נכונים, אבל רק ב-${_boardsDone().length} מתוך ${widget.boards} לוחות יש ${g.he}')),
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
  final int boards;
  final int? exercise;
  final Map<BoardPosition, CarpetTile> board;
  final List<FoundShape> hits;
  const _ShapeFound(
      {required this.goal,
      required this.size,
      required this.boards,
      required this.exercise,
      required this.board,
      required this.hits});

  @override
  Widget build(BuildContext context) {
    final lang = AppLocalizations.of(context).language;
    final ex = exercise;
    final nextExercise =
        ex != null && ex + 1 < shapeExercises.length ? ex + 1 : null;
    final next = ex == null && size < 6 ? size + 1 : null;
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
                  _t(lang, 'You built ${shapeCount(lang, goal, boards)}',
                      'Formaste ${shapeCount(lang, goal, boards)}',
                      'בנית ${shapeCount(lang, goal, boards)}'),
                  style: const TextStyle(color: Colors.white70, fontSize: 20)),
              const SizedBox(height: 20),
              LayoutBuilder(builder: (context, box) {
                // Several boards: two per row, a gap of one piece between.
                final perRow = boards == 1 ? 1 : 2;
                final rows = (boards + perRow - 1) ~/ perRow;
                (int, int) at(int r, int col) {
                  final b = col ~/ (size + 1), c = col % (size + 1);
                  return (
                    (b ~/ perRow) * (size + 1) + r,
                    (b % perRow) * (size + 1) + c
                  );
                }

                final w = perRow * size + perRow - 1;
                final h = rows * size + rows - 1;
                final side = box.maxWidth.clamp(0.0, 380.0);
                final cell = side / (w > h ? w : h);
                final shown = [
                  for (final f in hits)
                    FoundShape(f.shape, f.color, {
                      for (final (r, c, s) in f.triangles)
                        (at(r, c).$1, at(r, c).$2, s)
                    })
                ];
                return Directionality(
                  textDirection: TextDirection.ltr,
                  child: SizedBox(
                    width: cell * w,
                    height: cell * h,
                    child: Stack(children: [
                      for (var b = 0; b < boards; b++)
                        for (var r = 0; r < size; r++)
                          for (var c = 0; c < size; c++)
                            Positioned(
                              left: at(r, b * (size + 1) + c).$2 * cell + 3,
                              top: at(r, b * (size + 1) + c).$1 * cell + 3,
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
                          left: at(e.key.row, e.key.col).$2 * cell,
                          top: at(e.key.row, e.key.col).$1 * cell,
                          child: TileWidget(tile: e.value, size: cell),
                        ),
                      Positioned.fill(
                          child: CustomPaint(
                              painter: ShapeOutlinePainter(shown, cell))),
                    ]),
                  ),
                );
              }),
              const SizedBox(height: 28),
              if (nextExercise != null)
                FilledButton(
                  key: const ValueKey('shape_next'),
                  style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 28, vertical: 14)),
                  onPressed: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              ShapeChallengeScreen.exercise(nextExercise))),
                  child: Text(
                      _t(lang, 'Exercise ${nextExercise + 1}',
                          'Ejercicio ${nextExercise + 1}',
                          'תרגיל ${nextExercise + 1}'),
                      style: const TextStyle(fontSize: 20)),
                ),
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
