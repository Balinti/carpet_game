import 'dart:async';

import 'package:flutter/material.dart';

import '../admin/replay_logic.dart';
import '../admin/replay_screen.dart';
import '../assessment/assessment.dart';
import '../game/bot_player.dart';
import '../game/game_state.dart';
import '../l10n/app_localizations.dart';
import '../models/models.dart';
import '../widgets/visual_style.dart';
import 'game_screen.dart';

/// The bot plays the assessment boards by itself, then explains its game.
///
/// With [player]: the bot gets exactly the pieces that player got and both
/// games are shown next to each other. Nothing is saved to the player's
/// results: the bot's numbers must not mix with a person's.
class BotScreen extends StatefulWidget {
  final AssessmentResult? player;
  final List<int> rounds;
  final List<int> boards;
  final Clock? clock;
  final int? seed;

  /// Wait between two actions at normal speed.
  final Duration pace;
  final Duration solvedPause;

  const BotScreen({
    super.key,
    this.player,
    this.rounds = const [2, 3, 6],
    this.boards = const [1, 2, 1],
    this.clock,
    this.seed,
    this.pace = const Duration(milliseconds: 700),
    this.solvedPause = const Duration(milliseconds: 1500),
  });

  @override
  State<BotScreen> createState() => _BotScreenState();
}

class _BotScreenState extends State<BotScreen> {
  late final AssessmentRecorder _recorder =
      AssessmentRecorder(clock: widget.clock);
  late final List<(int, int, List<CarpetTile>?)> _rounds = [
    if (widget.player == null)
      for (var i = 0; i < widget.rounds.length; i++)
        (widget.rounds[i], widget.boards[i], null)
    else
      for (final r in widget.player!.rounds)
        (r.gridSize, r.boards, _deal(r.deal, r.gridSize, r.boards)),
  ];
  final List<BotPlan?> _plans = [];
  GameState? _game;
  BotPlayer? _bot;
  int _round = 0;
  int _speed = 1;
  bool _thinking = true;
  AssessmentResult? _result;
  Timer? _timer;

  /// Null when the saved deal can't be read: the bot gets a new one.
  static List<CarpetTile>? _deal(List<String> codes, int size, int boards) {
    final out = [for (final c in codes) parseDealPiece(c)];
    if (out.contains(null) || out.length < size * size * boards) return null;
    return out.cast<CarpetTile>();
  }

  @override
  void initState() {
    super.initState();
    _startRound();
  }

  void _startRound() {
    final (size, boards, deal) = _rounds[_round];
    final old = _game;
    _game = GameState.newPractice(size, boards: boards, deal: deal);
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    setState(() => _thinking = true);
    // Let the board appear before the thinking.
    _timer = Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      final g = _game!;
      final plan = BotPlan.of(g, seed: widget.seed);
      _plans.add(plan);
      setState(() => _thinking = false);
      _recorder.startRound(size, boards: boards);
      g.recorder = _recorder;
      if (plan == null) {
        // No board found (never seen): stop this one honestly.
        _recorder.onGiveUp();
        _timer = Timer(widget.solvedPause, _advance);
        return;
      }
      _bot = BotPlayer(g, plan, pace: () => widget.pace ~/ _speed)..start();
    });
  }

  void _onSolved() {
    if (_timer?.isActive ?? false) return;
    _timer = Timer(widget.solvedPause, _advance);
  }

  void _advance() {
    if (!mounted) return;
    _bot?.stop();
    _recorder.completeRound();
    if (_round + 1 < _rounds.length) {
      _round++;
      _startRound();
      return;
    }
    setState(() => _result = _recorder.buildResult());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _bot?.stop();
    _game?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    if (result != null) {
      return BotReport(bot: result, plans: _plans, player: widget.player);
    }
    final st = VisualStyle.current.isClassic
        ? VisualStyle.soft3d
        : VisualStyle.current;
    return GameScreen(
      key: ValueKey('bot_round_$_round'),
      mode: GameMode.regularFlow,
      practiceGridSize: _rounds[_round].$1,
      gameState: _game,
      onSolved: _onSolved,
      showRestart: false,
      spectatorTools: [
        IconButton(
          key: const ValueKey('bot_exit'),
          icon: Icon(Icons.close, color: st.onTray),
          onPressed: () => Navigator.maybePop(context),
        ),
        Icon(_thinking ? Icons.psychology_alt_rounded : Icons.smart_toy_rounded,
            key: const ValueKey('bot_face'), color: st.palette[3], size: 32),
        TextButton(
          key: const ValueKey('bot_speed'),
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

/// What the bot did, why, and (with [player]) both games side by side.
class BotReport extends StatelessWidget {
  final AssessmentResult bot;
  final List<BotPlan?> plans;
  final AssessmentResult? player;
  const BotReport(
      {super.key, required this.bot, required this.plans, this.player});

  @override
  Widget build(BuildContext context) {
    final st = VisualStyle.current.isClassic
        ? VisualStyle.soft3d
        : VisualStyle.current;
    final he = AppLocalizations.of(context).language == AppLanguage.hebrew;
    String t(String h, String e) => he ? h : e;
    TextStyle style(double size, [FontWeight w = FontWeight.w500]) => TextStyle(
        color: st.onTray, fontSize: size, fontWeight: w, height: 1.35);
    Widget box(Widget child) => Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 680),
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: st.trayCard,
            borderRadius: BorderRadius.circular(16),
          ),
          child: child,
        );

    Widget cell(String s, {bool head = false, Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
          child: Text(s,
              textAlign: TextAlign.center,
              style: style(
                      head ? 13 : 16, head ? FontWeight.w600 : FontWeight.w800)
                  .copyWith(color: color)),
        );

    Widget round(int i) {
      final b = bot.rounds[i];
      final plan = i < plans.length ? plans[i] : null;
      final p = player != null && i < player!.rounds.length
          ? player!.rounds[i]
          : null;
      // Same start only when the player's pieces were saved.
      final same = p != null && p.deal.isNotEmpty && _sameDeal(p, b);
      final rows = <(String, String, String?)>[
        (
          t('סיבובים', 'Rotations'),
          '${b.rotations}',
          p == null ? null : '${p.rotations}'
        ),
        (
          t('החלפות וחרטות', 'Switches'),
          '${b.switches}',
          p == null ? null : '${p.switches}'
        ),
        (
          t('בדיקות שגויות', 'Wrong checks'),
          '${b.wrongFinishChecks}',
          p == null ? null : '${p.wrongFinishChecks}'
        ),
      ];
      return box(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(b.label,
                textDirection: TextDirection.ltr,
                style: style(20, FontWeight.w900)
                    .copyWith(color: AssessmentReport.roundColor(st, i))),
            const Spacer(),
            TextButton.icon(
              key: ValueKey('bot_replay_$i'),
              icon: Icon(Icons.play_circle_outline, color: st.onTray),
              label: Text(t('הקלטה', 'Recording'), style: style(14)),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => RoundReplayScreen(
                    deal: b.deal,
                    moves: b.moves,
                    gridSize: b.gridSize,
                    boards: b.boards,
                    title: '${t('הבוט', 'The bot')} ${b.label}',
                  ),
                ),
              ),
            ),
          ]),
          Table(
            columnWidths: const {0: FlexColumnWidth(2)},
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(children: [
                cell('', head: true),
                cell(t('הבוט', 'Bot'), head: true),
                if (p != null) cell(t('את/ה', 'You'), head: true),
              ]),
              for (final (label, a, c) in rows)
                TableRow(children: [
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(label, style: style(15))),
                  cell(a, color: Colors.greenAccent),
                  if (c != null) cell(c),
                ]),
            ],
          ),
          if (p != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                  [
                    same
                        ? t('אותם חלקים בדיוק, באותו סדר התחלתי.',
                            'Exactly the same pieces, dealt the same way.')
                        : t('החלקים חולקו מחדש, כי החלוקה של המשחק הזה לא נשמרה.',
                            'The pieces were dealt again: the deal of this game was not saved.'),
                    if (p.gaveUp)
                      t('הלוח הזה נעצר באמצע.',
                          'This board was stopped early.'),
                  ].join(' '),
                  style: style(13)
                      .copyWith(color: st.onTray.withValues(alpha: 0.7))),
            ),
          if (plan == null)
            Text(
                t('הבוט לא מצא פתרון ללוח הזה.',
                    'The bot found no solution for this board.'),
                style: style(15))
          else if (b.gridSize >= 5) ...[
            const SizedBox(height: 8),
            Text(
                t('• התחיל מחלקים בצבע אחד או עם שלושה משולשים זהים: ${plan.simpleEarly} מתוך ${plan.simpleUsed} הונחו בחצי הראשון.',
                    '• Started with one-color and three-alike pieces: ${plan.simpleEarly} of ${plan.simpleUsed} were placed in the first half.'),
                style: style(15)),
            Text(
                t('• בתכנון נתקל ב-${plan.deadEnds} מבויים סתומים. בלי סדר קבוע, אותו לוח: בדרך כלל ${plan.deadEndsNoOrder}.',
                    '• Met ${plan.deadEnds} dead ends while planning. With no fixed order, same board: usually ${plan.deadEndsNoOrder}.'),
                style: style(15)),
          ],
        ],
      ));
    }

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: st.boardBackground,
          ),
        ),
        child: SafeArea(
          child: Directionality(
            textDirection: he ? TextDirection.rtl : TextDirection.ltr,
            child: Column(children: [
              Row(children: [
                IconButton(
                  key: const ValueKey('bot_report_back'),
                  icon: Icon(Icons.arrow_back, color: st.onTray),
                  onPressed: () => Navigator.maybePop(context),
                ),
                Icon(Icons.smart_toy_rounded, color: st.palette[3]),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                      player == null
                          ? t('המשחק של הבוט', "The bot's game")
                          : t('את/ה מול הבוט', 'You and the bot'),
                      style: style(20, FontWeight.w900)),
                ),
              ]),
              Expanded(
                child: SingleChildScrollView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Center(
                    child: Column(children: [
                      for (var i = 0; i < bot.rounds.length; i++) round(i),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: Text(
                            t('הבוט מתכנן את כל הלוח לפני החלק הראשון ומבצע בקצב קבוע, לכן הזמן שלו לא מושווה.',
                                'The bot plans the whole board before its first piece and plays at a fixed pace, so its time is not compared.'),
                            style: style(13).copyWith(
                                color: st.onTray.withValues(alpha: 0.7))),
                      ),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  static bool _sameDeal(RoundMetrics a, RoundMetrics b) =>
      a.deal.length == b.deal.length &&
      [for (var i = 0; i < a.deal.length; i++) a.deal[i] == b.deal[i]]
          .every((x) => x);
}
