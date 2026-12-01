import 'assessment_models.dart';

enum PickPace { fast, medium, slow }

enum Signs { low, some, high }

/// Plain-language observations about HOW the player worked.
///
/// The limits below are first guesses, not norms: they have not been checked
/// against any group of players. Tune them here (Shemer). The sentences
/// describe behavior in the game; they are not a diagnosis.
class AssessmentInsights {
  /// Median wait before picking a piece: below = fast, above = slow.
  static const fastPickMs = 1500;
  static const slowPickMs = 6000;

  /// Switches per square of the board: below = planned, above = trial & error.
  static const fewSwitches = 0.2;
  static const manySwitches = 0.6;

  /// "I finished" pressed this soon after the last action = fast.
  static const fastFinishMs = 1000;

  /// Below this many picks there is too little to say anything.
  static const minPicks = 4;

  final PickPace? pace;
  final int? medianPickMs;

  /// Pieces put back, replaced, moved or let go without being placed.
  final int switches;
  final double? switchesPerCell;
  final Signs? trialAndError;
  final bool fastAndManySwitches;

  final int wrongFinishes;
  final int fastWrongFinishes;
  final int extraFinishTaps;

  /// Signs of pressure around the "I finished" button.
  final Signs? pressure;

  const AssessmentInsights._({
    required this.pace,
    required this.medianPickMs,
    required this.switches,
    required this.switchesPerCell,
    required this.trialAndError,
    required this.fastAndManySwitches,
    required this.wrongFinishes,
    required this.fastWrongFinishes,
    required this.extraFinishTaps,
    required this.pressure,
  });

  static int? median(List<int> v) {
    if (v.isEmpty) return null;
    final s = [...v]..sort();
    final m = s.length ~/ 2;
    return s.length.isOdd ? s[m] : ((s[m - 1] + s[m]) / 2).round();
  }

  factory AssessmentInsights.of(AssessmentResult result) {
    // Rounds saved before these measurements existed are left out.
    final rs = result.rounds.where((r) => r.hasBehavior).toList();
    final delays = [for (final r in rs) ...r.pickDelaysMs];
    final enough = delays.length >= minPicks;
    final med = enough ? median(delays) : null;
    final pace = med == null
        ? null
        : med < fastPickMs
            ? PickPace.fast
            : med > slowPickMs
                ? PickPace.slow
                : PickPace.medium;

    final switches = rs.fold<int>(0, (s, r) => s + r.switches);
    final cells = rs.fold<int>(0, (s, r) => s + r.cells);
    final per = enough && cells > 0 ? switches / cells : null;
    final trial = per == null
        ? null
        : per < fewSwitches
            ? Signs.low
            : per > manySwitches
                ? Signs.high
                : Signs.some;

    final checks = [for (final r in rs) ...r.finishChecks];
    final wrong = checks.where((c) => !c.ok).length;
    final fastWrong =
        checks.where((c) => !c.ok && c.delayMs < fastFinishMs).length;
    final extra = rs.fold<int>(0, (s, r) => s + r.extraFinishTaps);
    final gaveUp = rs.any((r) => r.gaveUp);
    Signs? pressure;
    if (checks.isNotEmpty || extra > 0 || gaveUp) {
      final points = (extra >= 3 ? 1 : 0) +
          (extra >= 8 ? 1 : 0) +
          (wrong >= 3 ? 1 : 0) +
          (fastWrong >= 2 ? 1 : 0) +
          (gaveUp ? 1 : 0);
      pressure = points == 0
          ? Signs.low
          : points >= 3
              ? Signs.high
              : Signs.some;
    }
    return AssessmentInsights._(
      pace: pace,
      medianPickMs: med,
      switches: switches,
      switchesPerCell: per,
      trialAndError: trial,
      fastAndManySwitches: pace == PickPace.fast && trial == Signs.high,
      wrongFinishes: wrong,
      fastWrongFinishes: fastWrong,
      extraFinishTaps: extra,
      pressure: pressure,
    );
  }

  static String _s(int ms) => (ms / 1000).toStringAsFixed(1);

  /// The sentences. [professional] adds the interpretation words (impulsive,
  /// trial and error, frustration) and is only used in the coach dashboard;
  /// the player gets the same facts in neutral words.
  List<String> sentences({required bool he, bool professional = false}) {
    String t(String h, String e) => he ? h : e;
    final out = <String>[];
    final m = medianPickMs;
    if (m != null && pace != null) {
      final s = _s(m);
      out.add(switch (pace!) {
        PickPace.fast => t(
            'בחירת החלקים הייתה מהירה: בדרך כלל $s שניות לפני כל חלק.',
            'Pieces were picked quickly: usually $s seconds before each one.'),
        PickPace.medium => t(
            'קצב בחירת החלקים היה בינוני: בדרך כלל $s שניות לפני כל חלק.',
            'Pieces were picked at a medium pace: usually $s seconds before each one.'),
        PickPace.slow => t(
            'לפני כל חלק היה זמן חיפוש וחשיבה: בדרך כלל $s שניות.',
            'There was time to search and think before each piece: usually $s seconds.'),
      });
    }
    switch (trialAndError) {
      case Signs.low:
        out.add(t(
            'כמעט לא היו החלפות או חרטות ($switches): העבודה נראית מתוכננת.',
            'Almost no switches or take-backs ($switches): the work looks planned.'));
      case Signs.some:
        out.add(t('היו כמה החלפות וחרטות ($switches) בדרך לפתרון.',
            'There were some switches and take-backs ($switches) on the way.'));
      case Signs.high:
        out.add(professional
            ? t('היו הרבה החלפות וחרטות ($switches): סגנון שמתאים לניסוי וטעייה.',
                'Many switches and take-backs ($switches): consistent with a trial-and-error style.')
            : t('היו הרבה החלפות וחרטות ($switches). אפשר לנסות לתכנן לפני שמרימים חלק.',
                'Many switches and take-backs ($switches). Try planning before lifting a piece.'));
      case null:
        break;
    }
    if (fastAndManySwitches && professional) {
      out.add(t(
          'בחירה מהירה יחד עם הרבה החלפות עשויה להצביע על עבודה אימפולסיבית.',
          'Fast picking together with many switches may point to impulsive work.'));
    }
    if (professional) {
      final facts = t(
          'בדיקות שגויות: $wrongFinishes, מהן מהירות: $fastWrongFinishes, לחיצות מיותרות על "סיימתי": $extraFinishTaps',
          'wrong checks: $wrongFinishes, of them fast: $fastWrongFinishes, extra taps on "I finished": $extraFinishTaps');
      switch (pressure) {
        case Signs.low:
          out.add(t('לא נראו סימני תסכול סביב כפתור "סיימתי" ($facts).',
              'No signs of frustration around the "I finished" button ($facts).'));
        case Signs.some:
          out.add(t('נראו סימני תסכול מסוימים ($facts).',
              'Some signs of possible frustration ($facts).'));
        case Signs.high:
          out.add(t('נראו סימני תסכול רבים ($facts).',
              'Many signs of possible frustration ($facts).'));
        case null:
          break;
      }
    } else if (wrongFinishes >= 2) {
      out.add(t(
          'הכפתור "סיימתי" נלחץ $wrongFinishes פעמים לפני שהלוח היה נכון. כדאי לבדוק את כל הצבעים לפני שלוחצים.',
          '"I finished" was pressed $wrongFinishes times before the board was right. Check all the colors before pressing.'));
    }
    return out;
  }
}
