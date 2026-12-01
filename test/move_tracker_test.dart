import 'package:carpet_game/game/game_state.dart';
import 'package:carpet_game/game/move_tracker.dart';
import 'package:carpet_game/models/board_position.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<Map<String, Object?>> chunks;
  late List<String> ids;
  var now = DateTime(2026);

  MoveTracker make({int maxMoves = 25}) {
    chunks = [];
    ids = [];
    return MoveTracker(
      info: {'mode': 'practice'},
      maxMoves: maxMoves,
      now: () => now,
      write: (id, d) async {
        ids.add(id);
        chunks.add(d);
      },
    );
  }

  List<Map<String, Object?>> moves() => [
        for (final c in chunks)
          ...(c['moves'] as List).cast<Map<String, Object?>>()
      ];

  test('practice: every move is sent, in order, with timestamps', () {
    final g = GameState.newPractice(2);
    final t = make()..attach(g);
    final a = g.currentPlayer.hand[0];
    g.selectTile(a);
    now = now.add(const Duration(milliseconds: 700));
    g.rotateSelectedTile();
    g.placeTile(const BoardPosition(0, 0));
    g.rotatePlacedTile(const BoardPosition(0, 0));
    g.swapTiles(const BoardPosition(0, 0), const BoardPosition(1, 1));
    g.returnTileToHand(const BoardPosition(1, 1));
    g.recordHelpOpened();
    g.giveUp();
    t.dispose();
    expect(moves().map((m) => m['k']), [
      'start', 'pick', 'rot', 'place', 'rot', 'move', 'back', 'help', //
      'giveup',
    ]);
    expect(moves().first['hand'], hasLength(36));
    expect(moves()[1]['t'], 0);
    expect(moves()[2]['t'], 700);
    expect(moves()[2]['at'], now.millisecondsSinceEpoch);
    expect([for (final m in moves()) m['n']], List.generate(9, (i) => i));
    g.recordHelpOpened(); // after dispose: not tracked
    expect(moves(), hasLength(9));
  });

  test('chunks by count; ids sort in order; failures never throw', () async {
    final g = GameState.newPractice(2);
    final t = make(maxMoves: 2)..attach(g);
    for (var i = 0; i < 5; i++) {
      g.recordHelpOpened();
    }
    t.dispose();
    expect(chunks, hasLength(3));
    expect([...ids]..sort(), ids);
    final bad = MoveTracker(
        info: const {}, maxMoves: 1, write: (_, __) async => throw 'x');
    bad.attach(g);
    bad.dispose();
    await Future<void>.delayed(Duration.zero);
  });

  testWidgets('sends what is waiting after a few seconds', (tester) async {
    final t = make()..attach(GameState.newPractice(2));
    expect(chunks, isEmpty);
    await tester.pump(const Duration(seconds: 5));
    expect(chunks, hasLength(1));
    t.dispose();
  });

  test('level path and restart record a new start', () {
    final g = GameState.newRegularFlow();
    final t = make()..attach(g);
    g.restart();
    t.dispose();
    expect(moves().map((m) => m['k']), ['start', 'start']);
    expect(moves().last['level'], 1);
  });
}
