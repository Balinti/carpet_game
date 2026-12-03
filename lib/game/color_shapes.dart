import '../models/models.dart';

/// Shemer's color shapes, recognized anywhere on a board of any size,
/// in any color, turned or mirrored.
///
/// Each piece is 4 triangles (top, right, bottom, left). Triangles of one
/// color that touch along an edge form one region; a region is a shape only
/// if it is exactly one of the templates below. Because a region is
/// everything of its color that touches it, a shape is always isolated:
/// a same-color triangle touching its outline from outside makes the region
/// bigger, and then it is no longer the shape (Shemer's rule).
enum ColorShape {
  /// A one-color piece with 4 triangles of its color around it.
  fullRhombus('מעוין צבע מלא', [
    (1, 1, 0), (1, 1, 1), (1, 1, 2), (1, 1, 3), //
    (0, 1, 2), (1, 2, 3), (2, 1, 0), (1, 0, 1),
  ]),

  /// Four large triangles meeting at the corner of 4 pieces.
  triangleRhombus('מעוין ארבעה משולשים', [
    (0, 0, 1), (0, 0, 2), (0, 1, 2), (0, 1, 3), //
    (1, 0, 0), (1, 0, 1), (1, 1, 0), (1, 1, 3),
  ]),

  /// A one-color piece with 2 large triangles on two sides: a right
  /// triangle whose legs are 2 pieces long.
  cornerTriangle('משולש ישר זווית', [
    (1, 1, 0), (1, 1, 1), (1, 1, 2), (1, 1, 3), //
    (0, 1, 1), (0, 1, 2), (1, 0, 1), (1, 0, 2),
  ]),

  /// A one-color piece with a large triangle on each side and a small
  /// triangle on top: a triangle with a 3-piece base.
  bigTriangle('משולש גדול', [
    (1, 1, 0), (1, 1, 1), (1, 1, 2), (1, 1, 3), //
    (0, 1, 2), (1, 0, 1), (1, 0, 2), (1, 2, 3), (1, 2, 2),
  ]),

  /// A one-color piece with 3 large and 2 small triangles: a rectangle
  /// standing on its corner.
  slantedRectangle('מלבן אלכסוני', [
    (1, 1, 0), (1, 1, 1), (1, 1, 2), (1, 1, 3), //
    (0, 1, 1), (0, 1, 2), (0, 2, 3), (0, 2, 2), (1, 2, 0), (1, 2, 3),
    (1, 0, 1), (2, 1, 0),
  ]);

  final String hebrewName;
  final List<(int, int, int)> cells;
  const ColorShape(this.hebrewName, this.cells);

  String get _key => _canonical(cells);
}

/// One shape found on the board.
class FoundShape {
  final ColorShape shape;
  final TileColor color;

  /// The triangles of the shape: (row, col, side 0=top 1=right 2=bottom 3=left).
  final Set<(int, int, int)> triangles;

  const FoundShape(this.shape, this.color, this.triangles);

  Set<BoardPosition> get positions =>
      {for (final (r, c, _) in triangles) BoardPosition(r, c)};

  @override
  String toString() => '${shape.name} ${color.name} at $positions';
}

class ColorShapes {
  static final Map<String, ColorShape> _byKey = {
    for (final s in ColorShape.values) s._key: s,
  };

  static TileColor _side(CarpetTile t, int s) =>
      switch (s) { 0 => t.top, 1 => t.right, 2 => t.bottom, _ => t.left };

  /// Every Shemer shape on [board] (empty cells are simply not a color).
  static List<FoundShape> find(Map<BoardPosition, CarpetTile> board) {
    final seen = <(int, int, int)>{};
    final found = <FoundShape>[];
    for (final e in board.entries) {
      for (var s = 0; s < 4; s++) {
        final start = (e.key.row, e.key.col, s);
        if (seen.contains(start)) continue;
        final color = _side(e.value, s);
        final region = <(int, int, int)>{start};
        final todo = [start];
        seen.add(start);
        while (todo.isNotEmpty) {
          final (r, c, side) = todo.removeLast();
          for (final n in _touching(r, c, side)) {
            if (seen.contains(n)) continue;
            final t = board[BoardPosition(n.$1, n.$2)];
            if (t == null || _side(t, n.$3) != color) continue;
            seen.add(n);
            region.add(n);
            todo.add(n);
          }
        }
        final shape = _byKey[_canonical(region)];
        if (shape != null) found.add(FoundShape(shape, color, region));
      }
    }
    return found;
  }

  /// Triangles sharing an edge with triangle (r, c, side): the two other
  /// triangles of the piece next to it, and the facing one on the next piece.
  static List<(int, int, int)> _touching(int r, int c, int side) {
    final (dr, dc) = switch (side) {
      0 => (-1, 0),
      1 => (0, 1),
      2 => (1, 0),
      _ => (0, -1),
    };
    return [
      (r, c, (side + 1) % 4),
      (r, c, (side + 3) % 4),
      (r + dr, c + dc, (side + 2) % 4),
    ];
  }
}

/// The same key for a set of triangles however it is moved, turned or
/// mirrored.
String _canonical(Iterable<(int, int, int)> cells) {
  String? best;
  var cur = cells.toList();
  for (var m = 0; m < 2; m++) {
    for (var k = 0; k < 4; k++) {
      final minR = cur.map((t) => t.$1).reduce((a, b) => a < b ? a : b);
      final minC = cur.map((t) => t.$2).reduce((a, b) => a < b ? a : b);
      final key = (cur
              .map((t) => '${t.$1 - minR},${t.$2 - minC},${t.$3}')
              .toList()
            ..sort())
          .join(';');
      if (best == null || key.compareTo(best) < 0) best = key;
      // Turn a quarter clockwise: (r, c) -> (c, -r), top -> right.
      cur = [for (final (r, c, s) in cur) (c, -r, (s + 1) % 4)];
    }
    // Mirror left-right: (r, c) -> (r, -c), right <-> left.
    cur = [
      for (final (r, c, s) in cur) (r, -c, s == 1 ? 3 : (s == 3 ? 1 : s))
    ];
  }
  return best!;
}
