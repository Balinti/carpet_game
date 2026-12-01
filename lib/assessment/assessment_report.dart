import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../widgets/visual_style.dart';
import '../admin/replay_screen.dart';
import 'assessment_models.dart';
import 'assessment_summary.dart';

/// Performance report for one finished assessment: a metrics row per round
/// plus two graphs (time per round, seconds before each piece).
/// Shown to the player at the end and to admins from the dashboard.
class AssessmentReport extends StatelessWidget {
  final AssessmentResult result;

  /// Coach wording in the sentences (admin dashboard).
  final bool professional;

  const AssessmentReport(
      {super.key, required this.result, this.professional = false});

  static String formatDuration(int? ms) {
    if (ms == null) return '–';
    final s = ms / 1000;
    if (s < 60) return '${s.toStringAsFixed(1)}s';
    final m = ms ~/ 60000;
    final rest = ((ms % 60000) / 1000).round();
    return '$m:${rest.toString().padLeft(2, '0')}';
  }

  /// Color of round [i] in the graphs.
  static Color roundColor(VisualStyle st, int i) =>
      [st.palette[2], st.palette[3], st.palette[1], st.palette[0]][i % 4];

  @override
  Widget build(BuildContext context) {
    final st = _style();
    final he = AppLocalizations.of(context).language == AppLanguage.hebrew;
    String t(String h, String e) => he ? h : e;
    final legend = <(IconData, String)>[
      (Icons.timer_outlined, t('זמן לסיום', 'time to finish')),
      (
        Icons.rotate_right,
        t('סיבובים (שלך / מינימום)', 'rotations (yours / fewest)')
      ),
      (Icons.undo, t('החזרות לבונה', 'back to Builder')),
      (Icons.swap_horiz, t('החלפות וחרטות', 'switches and take-backs')),
      (Icons.help_outline, t('פתיחות עזרה', 'help opened')),
    ];
    // Short screens (phones): scroll, charts keep a fixed height.
    return LayoutBuilder(builder: (context, box) {
      // Upright phone: the three charts go under each other.
      final narrow = box.maxWidth < 600;
      final behavior = result.rounds.where((r) => r.hasBehavior).toList();
      final tight = narrow ||
          behavior.isNotEmpty ||
          box.maxHeight < 300 + 48.0 * result.rounds.length;
      Widget charts(Widget c) => tight
          ? SizedBox(height: narrow ? 3 * 220 + 20 : 230, child: c)
          : Expanded(child: c);
      final col = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Center(
                child:
                    InsightsPanel(result: result, professional: professional)),
          ),
          // What each icon in the rows means.
          Padding(
            padding: const EdgeInsets.only(bottom: 6, left: 4, right: 4),
            child: Wrap(
              key: const ValueKey('report_legend'),
              spacing: 14,
              runSpacing: 4,
              children: [
                for (final (icon, label) in legend)
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth - 8),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon, size: 16, color: st.onTray.withOpacity(0.7)),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(label,
                            style: TextStyle(
                                color: st.onTray.withOpacity(0.75),
                                fontSize: 13)),
                      ),
                    ]),
                  ),
              ],
            ),
          ),
          for (var i = 0; i < result.rounds.length; i++)
            _metricsRow(st, i, result.rounds[i], narrow),
          const SizedBox(height: 8),
          charts(
            Flex(
              direction: narrow ? Axis.vertical : Axis.horizontal,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 2,
                  child: _panel(
                    st,
                    Icons.timer_outlined,
                    t('זמן לכל שלב', 'Time per round'),
                    t('כמה זמן לקח לפתור כל לוח. עמודה נמוכה = מהיר יותר.',
                        'How long each board took. Lower bar = faster.'),
                    CustomPaint(
                      key: const ValueKey('report_round_bars'),
                      painter: _RoundBarsPainter(result.rounds, st),
                      size: Size.infinite,
                    ),
                  ),
                ),
                const SizedBox(width: 10, height: 10),
                Expanded(
                  flex: 2,
                  child: _panel(
                    st,
                    Icons.rotate_right,
                    t('סיבובים מול מינימום', 'Rotations vs fewest'),
                    t('עמודה מלאה = הסיבובים שעשית. עמודה שקופה = המינימום שהיה צריך כדי להגיע ללוח שבנית. ככל שהן קרובות, התכנון טוב יותר.',
                        'Solid bar = rotations you made. Faint bar = the fewest needed to reach the board you built. Closer = better planning.'),
                    CustomPaint(
                      key: const ValueKey('report_rotation_bars'),
                      painter: _RotationBarsPainter(result.rounds, st),
                      size: Size.infinite,
                    ),
                  ),
                ),
                const SizedBox(width: 10, height: 10),
                Expanded(
                  flex: 4,
                  child: _panel(
                    st,
                    Icons.show_chart,
                    t('זמן לפני כל חלק', 'Seconds before each piece'),
                    t('כל נקודה = שניות עד הנחת החלק הבא, לפי הסדר. קו נמוך ויציב = קצב אחיד; קפיצה גבוהה = עצירה או היסוס. הקו האפור מפריד בין השלבים.',
                        'Each dot = seconds until the next piece was placed, in order. Low, steady line = even pace; a spike = a pause or hesitation. The grey line separates rounds.'),
                    CustomPaint(
                      key: const ValueKey('report_piece_line'),
                      painter: _PieceTimesPainter(result.rounds, st),
                      size: Size.infinite,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (behavior.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: narrow ? 3 * 230 + 20 : 240,
              child: Flex(
                direction: narrow ? Axis.vertical : Axis.horizontal,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 4,
                    child: _panel(
                      st,
                      Icons.touch_app_outlined,
                      t('מהירות בחירת חלק', 'How fast each piece was picked'),
                      t('כל נקודה = שניות מהפעולה הקודמת ועד הרמת החלק. נקודות נמוכות = בחירה מהירה.',
                          'Each dot = seconds from the previous action to lifting the piece. Low dots = fast picking.'),
                      CustomPaint(
                        key: const ValueKey('report_pick_line'),
                        painter: _PieceTimesPainter(result.rounds, st, series: [
                          for (final r in result.rounds) r.pickDelaysMs
                        ]),
                        size: Size.infinite,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10, height: 10),
                  Expanded(
                    flex: 2,
                    child: _panel(
                      st,
                      Icons.swap_horiz,
                      t('הרמות מול מינימום', 'Pick-ups vs fewest'),
                      t('עמודה מלאה = כמה חלקים הורמו. עמודה שקופה = המינימום (חלק לכל משבצת).',
                          'Solid bar = pieces picked up. Faint bar = the fewest possible (one per square).'),
                      CustomPaint(
                        key: const ValueKey('report_pick_bars'),
                        painter: _RotationBarsPainter(result.rounds, st,
                            value: (r) => r.picks,
                            fewest: (r) => r.hasBehavior ? r.cells : null),
                        size: Size.infinite,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10, height: 10),
                  Expanded(
                    flex: 2,
                    child: _panel(
                      st,
                      Icons.check_circle_outline,
                      t('לחיצה על "סיימתי"', 'Pressing "I finished"'),
                      t('שניות מהפעולה האחרונה ועד הלחיצה. ירוק ✓ = הלוח נכון, אדום ✗ = עם טעות.',
                          'Seconds from the last action to the press. Green ✓ = right, red ✗ = with a mistake.'),
                      CustomPaint(
                        key: const ValueKey('report_finish_bars'),
                        painter: _FinishBarsPainter(result.rounds, st),
                        size: Size.infinite,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      );
      return tight ? SingleChildScrollView(child: col) : col;
    });
  }

  static VisualStyle _style() =>
      VisualStyle.current.isClassic ? VisualStyle.soft3d : VisualStyle.current;

  Widget _panel(VisualStyle st, IconData icon, String title, String explain,
          Widget chart) =>
      Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
        decoration: BoxDecoration(
          color: st.trayCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: st.boardFrame.withOpacity(0.4), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, color: st.onTray.withOpacity(0.8), size: 18),
              const SizedBox(width: 6),
              Flexible(
                child: Text(title,
                    style: TextStyle(
                        color: st.onTray,
                        fontSize: 14,
                        fontWeight: FontWeight.w800)),
              ),
            ]),
            const SizedBox(height: 2),
            Text(explain,
                style: TextStyle(
                    color: st.onTray.withOpacity(0.7),
                    fontSize: 11.5,
                    height: 1.25)),
            const SizedBox(height: 4),
            Expanded(child: chart),
          ],
        ),
      );

  Widget _metricsRow(VisualStyle st, int i, RoundMetrics r, bool narrow) {
    Widget cell(IconData icon, String value) => Expanded(
          child: Row(
            children: [
              Icon(icon,
                  color: st.onTray.withOpacity(0.75), size: narrow ? 15 : 20),
              SizedBox(width: narrow ? 2 : 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      color: st.onTray,
                      fontSize: narrow ? 13 : 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: EdgeInsets.symmetric(horizontal: narrow ? 6 : 12, vertical: 6),
      decoration: BoxDecoration(
        color: st.trayCard,
        borderRadius: BorderRadius.circular(14),
        border: Border(
          left: BorderSide(color: roundColor(st, i), width: 6),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: narrow ? 64 : 110,
            child: Text(
              r.label,
              style: TextStyle(
                color: roundColor(st, i),
                fontSize: narrow ? 13 : 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          cell(Icons.timer_outlined, formatDuration(r.durationMs)),
          cell(
              Icons.rotate_right,
              r.minRotations == null
                  ? '${r.rotations}'
                  : '${r.rotations} / ${r.minRotations}'),
          cell(Icons.undo, '${r.backToBuilder}'),
          cell(Icons.swap_horiz, r.hasBehavior ? '${r.switches}' : '–'),
          cell(Icons.help_outline, '${r.helpOpens}'),
        ],
      ),
    );
  }
}

TextPainter _label(String s, Color c, double size) => TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(color: c, fontSize: size, fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

/// One bar per round: seconds to solve.
class _RoundBarsPainter extends CustomPainter {
  final List<RoundMetrics> rounds;
  final VisualStyle st;
  _RoundBarsPainter(this.rounds, this.st);

  @override
  void paint(Canvas canvas, Size size) {
    if (rounds.isEmpty) return;
    const top = 18.0, bottom = 20.0;
    final h = size.height - top - bottom;
    final maxMs = rounds
        .map((r) => r.durationMs ?? 0)
        .fold<int>(1, (a, b) => math.max(a, b));
    final slot = size.width / rounds.length;
    final barW = math.min(slot * 0.6, 56.0);
    for (var i = 0; i < rounds.length; i++) {
      final r = rounds[i];
      final ms = r.durationMs ?? 0;
      final bh = h * ms / maxMs;
      final x = slot * i + (slot - barW) / 2;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(x, top + h - bh, barW, bh),
        topLeft: const Radius.circular(8),
        topRight: const Radius.circular(8),
      );
      canvas.drawRRect(
          rect, Paint()..color = AssessmentReport.roundColor(st, i));
      final v =
          _label(AssessmentReport.formatDuration(r.durationMs), st.onTray, 12);
      v.paint(canvas,
          Offset(x + barW / 2 - v.width / 2, top + h - bh - v.height - 2));
      final l = _label(r.label, st.onTray.withOpacity(0.8), 11);
      l.paint(canvas,
          Offset(slot * i + slot / 2 - l.width / 2, size.height - l.height));
    }
    canvas.drawLine(
      Offset(0, top + h),
      Offset(size.width, top + h),
      Paint()
        ..color = st.onTray.withOpacity(0.3)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _RoundBarsPainter old) => old.rounds != rounds;
}

/// Per round: rotations made (solid) next to the fewest needed (faint).
class _RotationBarsPainter extends CustomPainter {
  final List<RoundMetrics> rounds;
  final VisualStyle st;
  final int Function(RoundMetrics) value;
  final int? Function(RoundMetrics) fewest;
  _RotationBarsPainter(this.rounds, this.st,
      {this.value = _rotations, this.fewest = _minRotations});

  static int _rotations(RoundMetrics r) => r.rotations;
  static int? _minRotations(RoundMetrics r) => r.minRotations;

  @override
  void paint(Canvas canvas, Size size) {
    if (rounds.isEmpty) return;
    const top = 18.0, bottom = 20.0;
    final h = size.height - top - bottom;
    final maxV = rounds
        .map((r) => math.max(value(r), fewest(r) ?? 0))
        .fold<int>(1, (a, b) => math.max(a, b));
    final slot = size.width / rounds.length;
    final barW = math.min(slot * 0.32, 26.0);
    void bar(double x, int v, Color c, String text) {
      final bh = h * v / maxV;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(x, top + h - bh, barW, bh),
          topLeft: const Radius.circular(6),
          topRight: const Radius.circular(6),
        ),
        Paint()..color = c,
      );
      final l = _label(text, st.onTray, 11);
      l.paint(canvas,
          Offset(x + barW / 2 - l.width / 2, top + h - bh - l.height - 2));
    }

    for (var i = 0; i < rounds.length; i++) {
      final r = rounds[i];
      final c = AssessmentReport.roundColor(st, i);
      final x0 = slot * i + slot / 2 - barW - 2;
      bar(x0, value(r), c, '${value(r)}');
      final least = fewest(r);
      if (least != null) {
        bar(x0 + barW + 4, least, c.withOpacity(0.35), '$least');
      }
      final l = _label(r.label, st.onTray.withOpacity(0.8), 11);
      l.paint(canvas,
          Offset(slot * i + slot / 2 - l.width / 2, size.height - l.height));
    }
    canvas.drawLine(
      Offset(0, top + h),
      Offset(size.width, top + h),
      Paint()
        ..color = st.onTray.withOpacity(0.3)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _RotationBarsPainter old) =>
      old.rounds != rounds;
}

/// Seconds before each placed piece, all rounds in a row (pace and drift).
class _PieceTimesPainter extends CustomPainter {
  final List<RoundMetrics> rounds;
  final VisualStyle st;

  /// Values to draw per round (default: wait before each placement).
  final List<List<int>>? series;
  _PieceTimesPainter(this.rounds, this.st, {this.series});

  /// Per round: wait before each placement (first one from round start).
  static List<List<int>> gaps(List<RoundMetrics> rounds) => [
        for (final r in rounds)
          [
            if (r.placementTimestampsMs.isNotEmpty)
              r.placementTimestampsMs.first,
            ...r.placementIntervalsMs,
          ],
      ];

  @override
  void paint(Canvas canvas, Size size) {
    final all = series ?? gaps(rounds);
    final n = all.fold<int>(0, (s, g) => s + g.length);
    if (n == 0) return;
    const left = 30.0, bottom = 6.0, top = 4.0;
    final w = size.width - left;
    final h = size.height - top - bottom;
    final maxMs =
        all.expand((g) => g).fold<int>(1000, (a, b) => math.max(a, b));
    // Round the axis up to whole seconds.
    final maxS = (maxMs / 1000).ceil().toDouble();
    final grid = Paint()
      ..color = st.onTray.withOpacity(0.12)
      ..strokeWidth = 1;
    for (final f in [0.0, 0.5, 1.0]) {
      final y = top + h - h * f;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), grid);
      final t = _label(
          '${(maxS * f).toStringAsFixed(0)}s', st.onTray.withOpacity(0.6), 10);
      t.paint(canvas, Offset(0, y - t.height / 2));
    }
    final step = n > 1 ? w / (n - 1) : 0.0;
    var k = 0;
    for (var ri = 0; ri < all.length; ri++) {
      final color = AssessmentReport.roundColor(st, ri);
      final g = all[ri];
      if (ri > 0 && g.isNotEmpty) {
        final x = left + step * (k - 0.5);
        canvas.drawLine(
          Offset(x, top),
          Offset(x, top + h),
          Paint()
            ..color = st.onTray.withOpacity(0.25)
            ..strokeWidth = 1,
        );
      }
      final path = Path();
      final pts = <Offset>[];
      for (var j = 0; j < g.length; j++, k++) {
        final p = Offset(
          n > 1 ? left + step * k : left + w / 2,
          top + h - h * (g[j] / 1000) / maxS,
        );
        pts.add(p);
        j == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round,
      );
      for (final p in pts) {
        canvas.drawCircle(p, 4, Paint()..color = color);
        canvas.drawCircle(
          p,
          4,
          Paint()
            ..color = Colors.white.withOpacity(0.7)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PieceTimesPainter old) => old.rounds != rounds;
}

/// One bar per press of "I finished": seconds since the last action.
class _FinishBarsPainter extends CustomPainter {
  final List<RoundMetrics> rounds;
  final VisualStyle st;
  _FinishBarsPainter(this.rounds, this.st);

  @override
  void paint(Canvas canvas, Size size) {
    final all = [
      for (final r in rounds)
        for (final c in r.finishChecks) (r, c),
    ];
    if (all.isEmpty) return;
    const top = 18.0, bottom = 34.0;
    final h = size.height - top - bottom;
    final maxMs = all.fold<int>(1000, (a, e) => math.max(a, e.$2.delayMs));
    final slot = size.width / all.length;
    final barW = math.min(slot * 0.6, 34.0);
    final roomy = slot >= 30;
    for (var i = 0; i < all.length; i++) {
      final (r, c) = all[i];
      final color = c.ok ? Colors.greenAccent : Colors.redAccent;
      final bh = math.max(2.0, h * c.delayMs / maxMs);
      final cx = slot * i + slot / 2;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(cx - barW / 2, top + h - bh, barW, bh),
          topLeft: const Radius.circular(5),
          topRight: const Radius.circular(5),
        ),
        Paint()..color = color,
      );
      final mark = _label(c.ok ? '✓' : '✗', color, 12);
      mark.paint(canvas, Offset(cx - mark.width / 2, top + h + 1));
      if (!roomy) continue;
      final v =
          _label(AssessmentReport.formatDuration(c.delayMs), st.onTray, 11);
      if (v.width <= slot) {
        v.paint(canvas, Offset(cx - v.width / 2, top + h - bh - v.height - 2));
      }
      final l = _label(r.label, st.onTray.withOpacity(0.8), 10);
      if (l.width > slot) continue;
      l.paint(canvas, Offset(cx - l.width / 2, size.height - l.height));
    }
    canvas.drawLine(
      Offset(0, top + h),
      Offset(size.width, top + h),
      Paint()
        ..color = st.onTray.withOpacity(0.3)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _FinishBarsPainter old) => old.rounds != rounds;
}

/// Full-screen report with a back button (admin dashboard).
class AssessmentReportScreen extends StatelessWidget {
  final AssessmentResult result;
  final String? title;
  final bool professional;
  const AssessmentReportScreen(
      {super.key, required this.result, this.title, this.professional = false});

  @override
  Widget build(BuildContext context) {
    final st = AssessmentReport._style();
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
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back, color: st.onTray),
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  if (title != null)
                    Flexible(
                      child: Text(
                        title!,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: st.onTray,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  // Watch each round again, move by move.
                  for (final r in result.rounds)
                    if (r.moves.isNotEmpty)
                      TextButton.icon(
                        key: ValueKey('replay_${r.label}'),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => RoundReplayScreen(
                              deal: r.deal,
                              moves: r.moves,
                              gridSize: r.gridSize,
                              boards: r.boards,
                              title: r.label,
                            ),
                          ),
                        ),
                        icon: Icon(Icons.play_circle_outline, color: st.onTray),
                        label:
                            Text(r.label, style: TextStyle(color: st.onTray)),
                      ),
                ]),
                Expanded(
                    child: AssessmentReport(
                        result: result, professional: professional)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
