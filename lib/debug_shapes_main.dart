// Debug entry point: Shemer's color shapes on real pieces, first on 3x3
// boards (each shape in different places, turned and mirrored), then
// several at once on 6x6. After each board the recognizer
// (game/color_shapes.dart) outlines every shape it finds.
//   flutter run -t lib/debug_shapes_main.dart
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'game/color_shapes.dart';
import 'models/models.dart';
import 'widgets/tile_widget.dart';

/// (grid size, [(row, col, piece index in buildTileCodes, clockwise turns)]).
/// Found by a search over the 36 pieces (scratchpad scenes.py).
const _scenes = [
  (3, [(1, 2, 0, 1), (2, 1, 35, 2), (2, 2, 10, 0)]),
  (3, [(0, 0, 28, 0), (0, 1, 6, 3), (1, 0, 29, 0)]),
  (3, [(1, 1, 25, 2), (2, 0, 35, 2), (2, 1, 10, 0), (2, 2, 27, 3)]),
  (3, [(0, 1, 11, 1), (1, 1, 26, 0), (1, 2, 15, 3), (2, 1, 31, 1)]),
  (3, [(0, 1, 15, 0), (0, 2, 1, 1), (1, 0, 0, 3), (1, 1, 7, 0), (1, 2, 13, 1), (2, 1, 5, 3)]),
  (3, [(0, 0, 35, 2), (0, 1, 27, 3), (1, 0, 0, 0), (1, 1, 10, 0), (1, 2, 14, 2), (2, 1, 3, 3)]),
  (3, [(0, 1, 27, 0), (1, 0, 3, 1), (1, 1, 26, 0), (1, 2, 20, 2), (2, 1, 34, 0)]),
  (3, [(1, 0, 18, 2), (1, 1, 27, 3), (2, 0, 35, 1), (2, 1, 0, 3)]),
  (6, [(0, 1, 15, 0), (0, 2, 24, 2), (0, 4, 18, 3), (1, 0, 11, 2), (1, 1, 7, 0), (1, 2, 1, 2), (1, 4, 10, 0), (1, 5, 27, 3), (2, 1, 0, 2), (3, 4, 3, 3), (4, 1, 23, 2), (4, 3, 17, 2), (4, 4, 28, 0), (4, 5, 20, 1), (5, 0, 19, 1), (5, 1, 26, 0), (5, 2, 32, 3), (5, 4, 13, 0)]),
];

const _bg = Color(0xFF15172F);

void main() => runApp(const MaterialApp(
    debugShowCheckedModeBanner: false, home: _Start()));

class _Start extends StatelessWidget {
  const _Start();
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: _bg,
        body: Center(
          child: FilledButton(
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const _Shapes())),
            child: const Text('BOT'),
          ),
        ),
      );
}

class _Shapes extends StatefulWidget {
  const _Shapes();
  @override
  State<_Shapes> createState() => _ShapesState();
}

class _ShapesState extends State<_Shapes> {
  int _scene = 0;
  final Map<BoardPosition, CarpetTile> _board = {};
  List<FoundShape>? _found;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _play();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _wait(int ms) {
    final c = Completer<void>();
    _timer = Timer(Duration(milliseconds: ms), c.complete);
    return c.future;
  }

  Future<void> _play() async {
    await _wait(1200);
    for (var s = 0; s < _scenes.length; s++) {
      if (!mounted) return;
      setState(() {
        _scene = s;
        _board.clear();
        _found = null;
      });
      await _wait(700);
      for (final (r, c, i, t) in _scenes[s].$2) {
        var tile = CarpetTile.fromCode('p$i', CarpetTile.buildTileCodes[i]);
        for (var k = 0; k < t; k++) {
          tile = tile.rotateClockwise();
        }
        if (!mounted) return;
        setState(() => _board[BoardPosition(r, c)] = tile);
        await _wait(450);
      }
      await _wait(500);
      if (!mounted) return;
      setState(() => _found = ColorShapes.find(_board));
      await _wait(s == _scenes.length - 1 ? 5000 : 2600);
    }
  }

  static String _colorName(TileColor c) => switch (c) {
        TileColor.red => 'אדום',
        TileColor.green => 'ירוק',
        TileColor.blue => 'כחול',
        TileColor.yellow => 'צהוב',
      };

  @override
  Widget build(BuildContext context) {
    final n = _scenes[_scene].$1;
    final found = _found ?? const <FoundShape>[];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              const SizedBox(height: 8),
              Text('צורות של שמר · $n×$n',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w900)),
              const SizedBox(height: 16),
              LayoutBuilder(builder: (context, box) {
                final side = math.min(box.maxWidth, 420.0);
                final cell = side / n;
                return Directionality(
                  textDirection: TextDirection.ltr,
                  child: SizedBox(
                    width: side,
                    height: side,
                    child: Stack(children: [
                      for (var r = 0; r < n; r++)
                        for (var c = 0; c < n; c++)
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
                      for (final e in _board.entries)
                        Positioned(
                          left: e.key.col * cell,
                          top: e.key.row * cell,
                          child: TileWidget(tile: e.value, size: cell),
                        ),
                      Positioned.fill(
                          child: CustomPaint(painter: _Outlines(found, cell))),
                    ]),
                  ),
                );
              }),
              const SizedBox(height: 20),
              if (_found != null && found.isEmpty)
                const Text('אין צורה',
                    style: TextStyle(color: Colors.white70, fontSize: 20)),
              for (final (k, f) in found.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: Colors.white,
                      child: Text('${k + 1}',
                          style: const TextStyle(
                              color: Colors.black,
                              fontWeight: FontWeight.w900)),
                    ),
                    const SizedBox(width: 10),
                    Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                            color: f.color.toColor(),
                            borderRadius: BorderRadius.circular(4))),
                    const SizedBox(width: 10),
                    Text('${f.shape.hebrewName} · ${_colorName(f.color)}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w700)),
                  ]),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Draws the outline of each found shape: every triangle edge whose
/// neighbor triangle is not part of the shape.
class _Outlines extends CustomPainter {
  final List<FoundShape> found;
  final double cell;
  _Outlines(this.found, this.cell);

  @override
  void paint(Canvas canvas, Size size) {
    for (final (k, f) in found.indexed) {
      final path = Path();
      var sum = Offset.zero;
      for (final (r, c, s) in f.triangles) {
        final o = Offset((c + .5) * cell, (r + .5) * cell);
        final corners = [
          Offset(c * cell, r * cell),
          Offset((c + 1) * cell, r * cell),
          Offset((c + 1) * cell, (r + 1) * cell),
          Offset(c * cell, (r + 1) * cell),
        ];
        final a = corners[s], b = corners[(s + 1) % 4];
        sum += (o + a + b) / 3;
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
      final mid = sum / f.triangles.length.toDouble();
      canvas.drawCircle(mid, cell * .2, Paint()..color = Colors.white);
      final tp = TextPainter(
        text: TextSpan(
            text: '${k + 1}',
            style: TextStyle(
                color: Colors.black,
                fontSize: cell * .25,
                fontWeight: FontWeight.w900)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, mid - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _Outlines old) =>
      old.found != found || old.cell != cell;
}
