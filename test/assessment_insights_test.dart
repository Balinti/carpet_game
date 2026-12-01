import 'dart:convert';

import 'package:carpet_game/assessment/assessment.dart';
import 'package:flutter_test/flutter_test.dart';

RoundMetrics round({
  List<int>? delays = const [],
  int abandoned = 0,
  List<FinishCheck> checks = const [],
  int extra = 0,
  int? gaveUp,
}) =>
    RoundMetrics(
      gridSize: 2,
      startedAt: DateTime.utc(2026),
      pickDelays: delays,
      abandonedPicks: abandoned,
      finishChecks: checks,
      extraFinishTaps: extra,
      gaveUpMs: gaveUp,
    );

AssessmentInsights of(RoundMetrics r) => AssessmentInsights.of(
    AssessmentResult(startedAt: DateTime.utc(2026), rounds: [r]));

void main() {
  test('recorder: pick delays, abandoned picks, finish delay, extra taps', () {
    final clock = FakeClock(DateTime.utc(2026));
    final rec = AssessmentRecorder(clock: clock)..startRound(2);
    clock.advanceMs(1000);
    rec.onPick('a'); // 1000 after start
    clock.advanceMs(500);
    rec.onPick('b'); // switched: a abandoned, 500
    clock.advanceMs(300);
    rec.onPlace('b');
    clock.advanceMs(2000);
    rec.onPick('c'); // 2000
    clock.advanceMs(100);
    rec.onPickCancelled('c'); // abandoned
    rec.onHelpOpened();
    clock.advanceMs(60000); // reading help is not a pick delay
    rec.onPick('d');
    rec.onPlace('d');
    rec.onExtraFinishTap();
    clock.advanceMs(700);
    rec.onFinishCheck(correct: false);
    clock.advanceMs(400);
    rec.onFinishCheck(correct: true);
    rec.onSolved();
    rec.onExtraFinishTap(); // after solving: ignored
    final m = RoundMetrics.fromJson(
        jsonDecode(jsonEncode(rec.completeRound().toJson())));
    expect(m.pickDelaysMs, [1000, 500, 2000]);
    expect(m.picks, 4);
    expect(m.abandonedPicks, 2);
    expect(m.finishChecks.map((c) => (c.delayMs, c.ok)),
        [(700, false), (400, true)]);
    expect(m.extraFinishTaps, 1);
  });

  test('resume keeps the measurements and does not count time away', () {
    final clock = FakeClock(DateTime.utc(2026));
    final rec = AssessmentRecorder(clock: clock)..startRound(2);
    clock.advanceMs(1000);
    rec.onPick('a');
    rec.onPlace('a');
    final saved = rec.currentRound!, elapsed = rec.elapsedMs;
    clock.advanceMs(999999);
    final again = AssessmentRecorder(clock: clock)
      ..resumeRound(saved, elapsed);
    clock.advanceMs(800);
    again.onPick('b');
    expect(again.completeRound().pickDelaysMs, [1000, 800]);
  });

  test('pace and switches', () {
    expect(of(round(delays: [500, 600, 700, 800])).pace, PickPace.fast);
    expect(of(round(delays: [9000, 9000, 9000, 9000])).pace, PickPace.slow);
    expect(of(round(delays: [500])).pace, isNull); // too little data
    final fast = of(round(delays: [500, 600, 700, 800], abandoned: 4));
    expect(fast.trialAndError, Signs.high);
    expect(fast.fastAndManySwitches, isTrue);
    expect(
        of(round(delays: [500, 600, 700, 800])).fastAndManySwitches, isFalse);
  });

  test('pressure around the finish button', () {
    expect(of(round(checks: const [FinishCheck(200, true)])).pressure,
        Signs.low); // a fast press on a right board is fine
    expect(
        of(round(checks: const [
          FinishCheck(300, false),
          FinishCheck(300, false),
          FinishCheck(300, false),
        ], extra: 9))
            .pressure,
        Signs.high);
  });

  test('player never sees the interpretation words; coach does', () {
    final i = of(round(
      delays: [500, 600, 700, 800],
      abandoned: 4,
      checks: const [FinishCheck(300, false), FinishCheck(300, false)],
      extra: 9,
      gaveUp: 5,
    ));
    for (final he in [true, false]) {
      final player = i.sentences(he: he).join(' ');
      final coach = i.sentences(he: he, professional: true).join(' ');
      for (final w in he
          ? ['אימפולסיבי', 'תסכול', 'ניסוי וטעייה']
          : ['impulsive', 'frustration', 'trial-and-error']) {
        expect(player, isNot(contains(w)));
        expect(coach, contains(w));
      }
    }
  });

  test('old results without the measurements say nothing', () {
    expect(of(round(delays: null)).sentences(he: true), isEmpty);
  });
}
