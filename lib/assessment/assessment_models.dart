/// One press of "I finished": time since the last action, and the verdict.
class FinishCheck {
  final int delayMs;
  final bool ok;
  const FinishCheck(this.delayMs, this.ok);
}

/// Data recorded for one assessment round (one grid).
///
/// All `*Ms` timestamps are milliseconds since the round started.
class RoundMetrics {
  final int gridSize;

  /// Grids of [gridSize] shown side by side in this round (sharing one tray).
  final int boards;
  final DateTime startedAt;

  /// Round start → solved (null if the round was never solved).
  final int? durationMs;

  /// First interaction (pick, place, rotate, ...) since round start.
  final int? firstInteractionMs;

  final int rotationsCw;
  final int rotationsCcw;

  /// Timestamp of every placement of a tray piece onto the board.
  final List<int> placementTimestampsMs;

  /// Time between consecutive placements (length = placements - 1).
  final List<int> placementIntervalsMs;

  /// Time from picking a tray piece (tap select or drag start) to placing it.
  final List<int> pickToPlaceMs;

  /// Timestamps of every "back to Builder" (piece taken off the board).
  final List<int> backToBuilderTimestampsMs;

  final int helpOpens;

  /// Swaps / moves of pieces already on the board.
  final int boardMoves;

  /// Tray piece dropped onto an occupied square (old piece back to tray).
  final int replacements;

  /// Mismatched edges when the grid first became full (null = never full).
  final int? mismatchesWhenFirstFull;

  /// Fewest rotations that would have turned the pieces of the finished
  /// board from how they were dealt into place (null = unknown / unsolved).
  final int? minRotations;

  /// "I finished" pressed while the board still had mistakes.
  final int wrongFinishChecks;

  /// Time from the previous action to each pick of a tray piece (search /
  /// thinking time). Null in rounds saved before this was measured.
  final List<int>? pickDelays;
  List<int> get pickDelaysMs => pickDelays ?? const [];

  /// Tray pieces picked up (also those not placed).
  final int picks;

  /// Picked pieces let go, or changed for another, without being placed.
  final int abandonedPicks;

  /// Every press of "I finished" on a full board.
  final List<FinishCheck> finishChecks;

  /// Taps on "I finished" while there was nothing to check.
  final int extraFinishTaps;

  /// The measurements above exist for this round.
  bool get hasBehavior => pickDelays != null;

  /// Changes of mind: let go, replaced, moved or sent back.
  int get switches =>
      abandonedPicks + replacements + boardMoves + backToBuilder;

  /// Squares to fill.
  int get cells => gridSize * gridSize * boards;

  /// Times this round was left and continued later.
  final int resumes;

  /// When "I'm stuck" was pressed (null = didn't give up).
  final int? gaveUpMs;
  bool get gaveUp => gaveUpMs != null;

  /// Pieces dealt at round start, "id:TRBL" with color letters r/g/b/y.
  final List<String> deal;

  /// Every action in order, replayable: {t: ms, k: kind, ...}. Kinds:
  /// place {id,r,c,o[,out]}, rot {id,o[,r,c]}, move {r,c,r2,c2},
  /// back {id,r,c}, check {ok}, throw {ids}, giveup, solved.
  final List<Map<String, dynamic>> moves;

  const RoundMetrics({
    required this.gridSize,
    this.boards = 1,
    required this.startedAt,
    this.durationMs,
    this.firstInteractionMs,
    this.rotationsCw = 0,
    this.rotationsCcw = 0,
    this.placementTimestampsMs = const [],
    this.placementIntervalsMs = const [],
    this.pickToPlaceMs = const [],
    this.backToBuilderTimestampsMs = const [],
    this.helpOpens = 0,
    this.boardMoves = 0,
    this.replacements = 0,
    this.mismatchesWhenFirstFull,
    this.minRotations,
    this.wrongFinishChecks = 0,
    this.pickDelays,
    this.picks = 0,
    this.abandonedPicks = 0,
    this.finishChecks = const [],
    this.extraFinishTaps = 0,
    this.resumes = 0,
    this.gaveUpMs,
    this.deal = const [],
    this.moves = const [],
  });

  int get rotations => rotationsCw + rotationsCcw;
  int get backToBuilder => backToBuilderTimestampsMs.length;
  int get placements => placementTimestampsMs.length;
  bool get solved => durationMs != null;

  /// e.g. "2×2" or "2×(3×3)".
  String get label =>
      boards > 1 ? '$boards×($gridSize×$gridSize)' : '$gridSize×$gridSize';

  /// Time from the first interaction to solved, if both are known.
  int? get activeDurationMs =>
      durationMs == null ? null : durationMs! - (firstInteractionMs ?? 0);

  Map<String, dynamic> toJson() => {
        'gridSize': gridSize,
        'boards': boards,
        'startedAt': startedAt.toUtc().toIso8601String(),
        'durationMs': durationMs,
        'firstInteractionMs': firstInteractionMs,
        'rotationsCw': rotationsCw,
        'rotationsCcw': rotationsCcw,
        'placementTimestampsMs': placementTimestampsMs,
        'placementIntervalsMs': placementIntervalsMs,
        'pickToPlaceMs': pickToPlaceMs,
        'backToBuilderTimestampsMs': backToBuilderTimestampsMs,
        'helpOpens': helpOpens,
        'boardMoves': boardMoves,
        'replacements': replacements,
        'mismatchesWhenFirstFull': mismatchesWhenFirstFull,
        'minRotations': minRotations,
        'wrongFinishChecks': wrongFinishChecks,
        'pickDelaysMs': pickDelays,
        'picks': picks,
        'abandonedPicks': abandonedPicks,
        'finishChecks': [
          for (final c in finishChecks) {'ms': c.delayMs, 'ok': c.ok},
        ],
        'extraFinishTaps': extraFinishTaps,
        'resumes': resumes,
        'gaveUpMs': gaveUpMs,
        'deal': deal,
        'moves': moves,
      };

  factory RoundMetrics.fromJson(Map<String, dynamic> j) {
    List<int> ints(String k) =>
        ((j[k] as List?) ?? const []).map((e) => (e as num).toInt()).toList();
    int? optInt(String k) => (j[k] as num?)?.toInt();
    return RoundMetrics(
      gridSize: (j['gridSize'] as num).toInt(),
      boards: (j['boards'] as num?)?.toInt() ?? 1,
      startedAt: DateTime.parse(j['startedAt'] as String),
      durationMs: optInt('durationMs'),
      firstInteractionMs: optInt('firstInteractionMs'),
      rotationsCw: optInt('rotationsCw') ?? 0,
      rotationsCcw: optInt('rotationsCcw') ?? 0,
      placementTimestampsMs: ints('placementTimestampsMs'),
      placementIntervalsMs: ints('placementIntervalsMs'),
      pickToPlaceMs: ints('pickToPlaceMs'),
      backToBuilderTimestampsMs: ints('backToBuilderTimestampsMs'),
      helpOpens: optInt('helpOpens') ?? 0,
      boardMoves: optInt('boardMoves') ?? 0,
      replacements: optInt('replacements') ?? 0,
      mismatchesWhenFirstFull: optInt('mismatchesWhenFirstFull'),
      minRotations: optInt('minRotations'),
      wrongFinishChecks: optInt('wrongFinishChecks') ?? 0,
      pickDelays: j['pickDelaysMs'] == null ? null : ints('pickDelaysMs'),
      picks: optInt('picks') ?? 0,
      abandonedPicks: optInt('abandonedPicks') ?? 0,
      finishChecks: [
        for (final c in ((j['finishChecks'] as List?) ?? const []).cast<Map>())
          FinishCheck((c['ms'] as num).toInt(), c['ok'] == true),
      ],
      extraFinishTaps: optInt('extraFinishTaps') ?? 0,
      resumes: optInt('resumes') ?? 0,
      gaveUpMs: optInt('gaveUpMs'),
      deal: ((j['deal'] as List?) ?? const []).map((e) => '$e').toList(),
      moves: ((j['moves'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
    );
  }
}

/// A full assessment: several rounds played in order.
class AssessmentResult {
  /// Local id (millis of startedAt by default); stores may use it as doc id.
  final String id;
  final DateTime startedAt;
  final DateTime? completedAt;

  /// Filled later by the auth layer (e.g. Firebase uid).
  final String? userId;
  final List<RoundMetrics> rounds;

  AssessmentResult({
    String? id,
    required this.startedAt,
    this.completedAt,
    this.userId,
    required this.rounds,
  }) : id = id ?? startedAt.toUtc().millisecondsSinceEpoch.toString();

  AssessmentResult copyWith({String? userId, DateTime? completedAt}) =>
      AssessmentResult(
        id: id,
        startedAt: startedAt,
        completedAt: completedAt ?? this.completedAt,
        userId: userId ?? this.userId,
        rounds: rounds,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'startedAt': startedAt.toUtc().toIso8601String(),
        'completedAt': completedAt?.toUtc().toIso8601String(),
        'userId': userId,
        'rounds': rounds.map((r) => r.toJson()).toList(),
      };

  factory AssessmentResult.fromJson(Map<String, dynamic> j) => AssessmentResult(
        id: j['id'] as String?,
        startedAt: DateTime.parse(j['startedAt'] as String),
        completedAt: j['completedAt'] == null
            ? null
            : DateTime.parse(j['completedAt'] as String),
        userId: j['userId'] as String?,
        rounds: ((j['rounds'] as List?) ?? const [])
            .map((r) =>
                RoundMetrics.fromJson(Map<String, dynamic>.from(r as Map)))
            .toList(),
      );
}
