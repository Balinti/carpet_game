// Debug entry point: the bot builds Shemer's 6×6 challenge with 7 diamonds:
// 4 "full color" diamonds (a one-color piece with 4 triangles around it),
// packed around one 4-color piece as in Shemer's photo, and 3 diamonds of
// 4 large triangles around a corner where 4 pieces meet.
//   flutter run -t lib/debug_diamonds_main.dart
//
// The board was found by a search over all 36 pieces (edges must match,
// exactly 7 one-color diamonds, and each diamond isolated: no triangle
// touching its outline from outside has its color).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'game/bot_player.dart';
import 'game/bot_solver.dart';
import 'game/game_state.dart';
import 'l10n/app_localizations.dart';
import 'models/models.dart';
import 'screens/game_screen.dart';
import 'widgets/tile_widget.dart';
import 'widgets/visual_style.dart';

/// (row, col, piece index in buildTileCodes, clockwise turns), row order.
const _moves = [
  (0, 0, 9, 0),
  (0, 1, 14, 2),
  (0, 2, 0, 1),
  (0, 3, 35, 3),
  (0, 4, 13, 3),
  (0, 5, 15, 1),
  (1, 0, 31, 3),
  (1, 1, 25, 2),
  (1, 2, 30, 3),
  (1, 3, 18, 0),
  (1, 4, 24, 0),
  (1, 5, 1, 2),
  (2, 0, 23, 0),
  (2, 1, 4, 1),
  (2, 2, 7, 1),
  (2, 3, 32, 1),
  (2, 4, 11, 2),
  (2, 5, 6, 1),
  (3, 0, 5, 3),
  (3, 1, 10, 0),
  (3, 2, 33, 0),
  (3, 3, 28, 3),
  (3, 4, 34, 2),
  (3, 5, 29, 0),
  (4, 0, 20, 3),
  (4, 1, 17, 0),
  (4, 2, 26, 0),
  (4, 3, 22, 3),
  (4, 4, 21, 2),
  (4, 5, 8, 3),
  (5, 0, 3, 3),
  (5, 1, 12, 1),
  (5, 2, 2, 2),
  (5, 3, 16, 2),
  (5, 4, 27, 3),
  (5, 5, 19, 2),
];

/// Full-color diamonds: centered on these pieces (row, col).
const _full = [(2, 2), (3, 1), (3, 3), (4, 2)];

/// Four-large-triangle diamonds: centered on these grid corners.
const _corners = [(1, 3), (2, 4), (1, 5)];

void main() => runApp(const _App());

class _App extends StatelessWidget {
  const _App();
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(useMaterial3: true),
        locale: AppLanguage.hebrew.locale,
        supportedLocales: AppLanguage.values.map((l) => l.locale),
        localizationsDelegates: const [
          AppLocalizationsDelegate(AppLanguage.hebrew),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const _DiamondBot())),
                child: const Text('BOT'),
              ),
            ),
          ),
        ),
      );
}

class _DiamondBot extends StatefulWidget {
  const _DiamondBot();
  @override
  State<_DiamondBot> createState() => _DiamondBotState();
}

class _DiamondBotState extends State<_DiamondBot> {
  late final List<CarpetTile> _pieces = [
    for (var i = 0; i < CarpetTile.buildTileCodes.length; i++)
      CarpetTile.fromCode('build_$i', CarpetTile.buildTileCodes[i]),
  ];
  late final GameState _game =
      GameState.newPractice(6, deal: List.of(_pieces)..shuffle(math.Random(7)));
  BotPlayer? _bot;
  Timer? _timer;
  bool _done = false;
  int _speed = 1;

  @override
  void initState() {
    super.initState();
    final plan = BotPlan([
      for (final (r, c, i, t) in _moves) ('build_$i', BoardPosition(r, c), t)
    ], 0, 0, 0, 0);
    _timer = Timer(const Duration(milliseconds: 1500), () {
      _bot = BotPlayer(_game, plan,
          pace: () => const Duration(milliseconds: 450) ~/ _speed)
        ..start();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _bot?.stop();
    _game.dispose();
    super.dispose();
  }

  void _onSolved() {
    if (_done) return;
    _done = true;
    _timer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = VisualStyle.current.isClassic
        ? VisualStyle.soft3d
        : VisualStyle.current;
    if (_done && !(_timer?.isActive ?? false)) {
      return _DiamondsShown(
          board: Map.of(_game.board), st: st, codeOf: GameState.orient);
    }
    return GameScreen(
      mode: GameMode.regularFlow,
      practiceGridSize: 6,
      gameState: _game,
      onSolved: _onSolved,
      showRestart: false,
      spectatorTools: [
        IconButton(
          icon: Icon(Icons.close, color: st.onTray),
          onPressed: () => Navigator.maybePop(context),
        ),
        Icon(Icons.smart_toy_rounded, color: st.palette[3], size: 32),
        TextButton(
          onPressed: () => setState(
              () => _speed = switch (_speed) { 1 => 2, 2 => 4, _ => 1 }),
          child: Text('$_speed×',
              textDirection: TextDirection.ltr,
              style: TextStyle(
                  color: st.onTray, fontSize: 18, fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }
}

/// The finished board with the 7 diamonds outlined and numbered.
class _DiamondsShown extends StatelessWidget {
  final Map<BoardPosition, CarpetTile> board;
  final VisualStyle st;
  final String Function(CarpetTile) codeOf;
  const _DiamondsShown(
      {required this.board, required this.st, required this.codeOf});

  @override
  Widget build(BuildContext context) {
    // The check the video relies on: 7 one-color diamonds, edges matching.
    String at(int r, int c) => codeOf(board[BoardPosition(r, c)]!);
    for (final (r, c) in _full) {
      assert(BotSolver.colors(at(r, c)) == 1);
    }
    for (final (i, j) in _corners) {
      final a = at(i - 1, j - 1), b = at(i - 1, j);
      final c = at(i, j - 1), d = at(i, j);
      assert(a[1] == a[2] && b[3] == b[2] && c[0] == c[1] && d[0] == d[3]);
    }
    return Scaffold(
      backgroundColor: const Color(0xFF15172F),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const SizedBox(height: 8),
              Text('6×6 · 7 מעוינים',
                  style: TextStyle(
                      color: st.onTray,
                      fontSize: 28,
                      fontWeight: FontWeight.w900)),
              const SizedBox(height: 16),
              LayoutBuilder(builder: (context, box) {
                final side = math.min(box.maxWidth, 420.0);
                final cell = side / 6;
                return SizedBox(
                  width: side,
                  height: side,
                  child: Stack(children: [
                    for (final e in board.entries)
                      Positioned(
                        left: e.key.col * cell,
                        top: e.key.row * cell,
                        child: TileWidget(tile: e.value, size: cell),
                      ),
                    Positioned.fill(
                        child: CustomPaint(painter: _Outlines(cell))),
                  ]),
                );
              }),
              const SizedBox(height: 20),
              _legend(
                  '1-4', 'צבע מלא: חלק בצבע אחד, ומסביבו 4 משולשים באותו צבע'),
              _legend('5-7', 'ארבעה משולשים גדולים שנפגשים בפינה'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _legend(String n, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
                color: Colors.white, borderRadius: BorderRadius.circular(8)),
            child: Text(n,
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                    color: Colors.black, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 10),
          Expanded(
              child: Text(text,
                  style: TextStyle(
                      color: st.onTray,
                      fontSize: 16,
                      fontWeight: FontWeight.w600))),
        ]),
      );
}

class _Outlines extends CustomPainter {
  final double cell;
  _Outlines(this.cell);

  @override
  void paint(Canvas canvas, Size size) {
    final centers = [
      for (final (r, c) in _full) Offset((c + .5) * cell, (r + .5) * cell),
      for (final (i, j) in _corners) Offset(j * cell, i * cell),
    ];
    for (var k = 0; k < centers.length; k++) {
      final o = centers[k];
      final path = Path()
        ..moveTo(o.dx, o.dy - cell)
        ..lineTo(o.dx + cell, o.dy)
        ..lineTo(o.dx, o.dy + cell)
        ..lineTo(o.dx - cell, o.dy)
        ..close();
      canvas.drawPath(
          path,
          Paint()
            ..color = Colors.black54
            ..style = PaintingStyle.stroke
            ..strokeWidth = 7);
      canvas.drawPath(
          path,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.5);
      canvas.drawCircle(o, cell * .22, Paint()..color = Colors.white);
      final tp = TextPainter(
        text: TextSpan(
            text: '${k + 1}',
            style: TextStyle(
                color: Colors.black,
                fontSize: cell * .28,
                fontWeight: FontWeight.w900)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, o - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
