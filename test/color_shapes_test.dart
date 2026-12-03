import 'package:carpet_game/game/color_shapes.dart';
import 'package:carpet_game/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// Board from rows of TRBL codes; '....' is an empty cell.
Map<BoardPosition, CarpetTile> board(List<String> rows) => {
      for (var r = 0; r < rows.length; r++)
        for (final (c, code) in rows[r].split(' ').indexed)
          if (code != '....')
            BoardPosition(r, c): CarpetTile.fromCode('$r$c', code),
    };

String found(Map<BoardPosition, CarpetTile> b) =>
    (ColorShapes.find(b).map((f) => '${f.shape.name}:${f.color.name}').toList()
          ..sort())
        .join(' ');

void main() {
  // Shemer's 3x3 screenshots (2 Dec 2026).
  test('right-angle triangle: one-color piece + 2 large triangles', () {
    expect(
        found(board([
          '.... .... ....',
          '.... .... gyyb',
          '.... ryyb yyyy',
        ])),
        'cornerTriangle:yellow');
  });

  test('big triangle: one-color piece + 2 large + 1 small triangle', () {
    expect(
        found(board([
          '.... .... ....',
          '.... bbyg ....',
          'ryyb yyyy bgyy',
        ])),
        'bigTriangle:yellow');
  });

  test('slanted rectangle: one-color piece + 3 large + 2 small', () {
    expect(
        found(board([
          '.... ybbr ggbb',
          'ybry bbbb bygb',
          '.... brgg ....',
        ])),
        'slantedRectangle:blue');
  });

  test('the 7-rhombus board (bot v4) has exactly the 7 rhombi', () {
    final b = board([
      'yyry gbgy ryyb bryy gbbr ygbb',
      'rggy ggyg yybg yggy bbgg bryb',
      'grbr ybyr bbbb ggrb gbyg yrrb',
      'bygr yyyy brgy rrrr yrgr rybr',
      'gryb ygyr gggg rgyg gbrg brbb',
      'ybrg ybrb gyrb yyby rgyy brgg',
    ]);
    expect(
        found(b),
        'fullRhombus:blue fullRhombus:green fullRhombus:red '
        'fullRhombus:yellow triangleRhombus:blue triangleRhombus:green '
        'triangleRhombus:yellow');
  });

  test('a same color touching from outside breaks the shape (bot v3 red)',
      () {
    final b = board([
      'gbrg yrrb gyyr yryy ybbr rgbb',
      'rbgy rgyb yybg yggy bbgg bygb',
      'gygg ybyy bbbb ggrb gyrg gyry',
      'gygr yyyy brgy rrrr rybr ryby',
      'gbgy yggb gggg ryrg bryy bybr',
      'grby grbr ggbr rybg ybry bbrb',
    ]);
    expect(found(b), isNot(contains('fullRhombus:red')));
  });

  test('every shape is found anywhere, turned or mirrored, on 3x3 to 6x6', () {
    const others = [TileColor.red, TileColor.green, TileColor.blue];
    for (final shape in ColorShape.values) {
      for (var mirror = 0; mirror < 2; mirror++) {
        for (var turn = 0; turn < 4; turn++) {
          var cells = shape.cells;
          if (mirror == 1) {
            cells = [
              for (final (r, c, s) in cells)
                (r, -c, s == 1 ? 3 : (s == 3 ? 1 : s))
            ];
          }
          for (var k = 0; k < turn; k++) {
            cells = [for (final (r, c, s) in cells) (c, -r, (s + 1) % 4)];
          }
          final minR = cells.map((t) => t.$1).reduce((a, b) => a < b ? a : b);
          final minC = cells.map((t) => t.$2).reduce((a, b) => a < b ? a : b);
          cells = [for (final (r, c, s) in cells) (r - minR, c - minC, s)];
          final h = cells.map((t) => t.$1).reduce((a, b) => a > b ? a : b) + 1;
          final w = cells.map((t) => t.$2).reduce((a, b) => a > b ? a : b) + 1;
          for (var n = 3; n <= 6; n++) {
            for (var dr = 0; dr + h <= n; dr++) {
              for (var dc = 0; dc + w <= n; dc++) {
                final yellow = {for (final (r, c, s) in cells) (r + dr, c + dc, s)};
                TileColor at(int r, int c, int s) => yellow.contains((r, c, s))
                    ? TileColor.yellow
                    : others[(r * 2 + c + s) % 3];
                final b = {
                  for (var r = 0; r < n; r++)
                    for (var c = 0; c < n; c++)
                      BoardPosition(r, c): CarpetTile(
                        id: '$r$c',
                        top: at(r, c, 0),
                        right: at(r, c, 1),
                        bottom: at(r, c, 2),
                        left: at(r, c, 3),
                      ),
                };
                final hits = ColorShapes.find(b).where((f) =>
                    f.color == TileColor.yellow &&
                    f.shape == shape &&
                    f.triangles.length == yellow.length &&
                    f.triangles.containsAll(yellow));
                expect(hits, hasLength(1),
                    reason: '$shape mirror=$mirror turn=$turn ${n}x$n at $dr,$dc');
              }
            }
          }
        }
      }
    }
  });
}
