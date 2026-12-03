import 'package:flutter/foundation.dart';
import '../assessment/assessment_recorder.dart';
import '../models/models.dart';
import 'shape_detector.dart';

/// Represents the state of a carpet tile game supporting Regular Flow and Shape Flow modes.
class GameState extends ChangeNotifier {
  final GameMode mode;
  final List<Player> players;
  final Map<BoardPosition, CarpetTile> board;
  final ScoreSystem score;
  final List<ScoreSystem> playerScores;

  int _currentPlayerIndex;
  CarpetTile? _selectedTile;
  String? _winner;
  bool _gameOver;
  String? _message;
  List<BoardPosition> _validPositions;
  List<BoardPosition> _allAdjacentPositions;
  PlacementResult? _lastPlacementResult;
  int _nextTileId;

  // Target grid size for the current level
  int _targetGridSize = 0;

  // Board boundaries
  int _minRow = 0;
  int _maxRow = 0;
  int _minCol = 0;
  int _maxCol = 0;

  // Undo support
  final List<_GameAction> _history = [];

  // === Regular Flow specific ===
  int _currentLevel = 1;

  /// Optional metrics recorder (assessment mode). Null in normal play.
  /// Attaching it records the dealt pieces (start of the move log).
  AssessmentRecorder? _recorder;
  AssessmentRecorder? get recorder => _recorder;
  set recorder(AssessmentRecorder? r) {
    _recorder = r;
    r?.onDeal([for (final t in currentPlayer.hand) tileCode(t)]);
  }

  /// "TRBL" color letters, e.g. "rgby" (move log / replay).
  static String orient(CarpetTile t) =>
      [t.top, t.right, t.bottom, t.left].map((c) => c.name[0]).join();
  static String tileCode(CarpetTile t) => '${t.id}:${orient(t)}';

  void _log(String kind, [Map<String, Object?> data = const {}]) {
    _recorder?.log(kind, data);
    onTrack?.call(kind, data);
  }

  /// Receives every move in every mode (see MoveTracker).
  void Function(String kind, Map<String, Object?> data)? onTrack;

  /// Moves only the live tracking needs (not part of the replayable log).
  void _track(String kind, [Map<String, Object?> data = const {}]) =>
      onTrack?.call(kind, data);

  /// Everything needed to replay from this moment.
  Map<String, Object?> trackSnapshot() => {
        'grid': _targetGridSize,
        'boards': _boards,
        if (_practiceGridSize == null) 'level': _currentLevel,
        if (mode == GameMode.shapeFlow) 'shape': _currentTargetShape?.name,
        'hand': [for (final t in currentPlayer.hand) tileCode(t)],
        'board': [
          for (final e in board.entries)
            {'r': e.key.row, 'c': e.key.col, 'p': tileCode(e.value)},
        ],
      };

  /// "I'm stuck": the player stops this board (kept for analysis).
  void giveUp() {
    _log('giveup');
    _recorder?.onGiveUp();
    notifyListeners();
  }

  bool _recordedFull = false;
  bool _recordedSolved = false;

  /// Tell the recorder about grid-full / solved transitions.
  void _recordBoardState() {
    final r = recorder;
    if (r == null) {
      if (checked && isSolved && !_recordedSolved) _track('solved');
      _recordedSolved = checked && isSolved;
      return;
    }
    if (isGridFull && !_recordedFull) {
      _recordedFull = true;
      r.onGridFull(_countMismatches());
    }
    if (checked && isSolved && !_recordedSolved) {
      _recordedSolved = true;
      _log('solved');
      r.onSolved(minRotations: minRotations());
    }
  }

  /// Practice/assessment boards are only judged after the player presses
  /// the "I finished" button (Shemer: no automatic check).
  bool get needsFinishCheck => _practiceGridSize != null;
  bool _checked = false;

  /// The player confirmed the full board (or no confirmation is needed).
  bool get checked => !needsFinishCheck || _checked;

  /// Full board waiting for the "I finished" button.
  bool get awaitingFinishCheck => needsFinishCheck && isGridFull && !_checked;

  /// Full board that was checked: show green (solved) or red (mistakes).
  bool get showResult => isGridFull && checked;

  /// Solved and confirmed by the player.
  bool get confirmedSolved => checked && isSolved;

  /// "I finished" pressed: judge the board now.
  void confirmFinished() {
    if (!isGridFull || _checked) return;
    _checked = true;
    recorder?.onFinishCheck(correct: isSolved);
    _log('check', {'ok': isSolved});
    _rejected = isSolved ? {} : _wrongPieceIds();
    _recordBoardState();
    notifyListeners();
  }

  /// "I finished" tapped while it is grey (nothing to check).
  void extraFinishTap() {
    recorder?.onExtraFinishTap();
    _track('extraFinish');
  }

  /// Pieces shown in red after a wrong "I finished"; they then go back to
  /// the Builder (Edoe: throw the wrong piece down instead of blinking).
  Set<String> _rejected = {};
  Set<String> get rejectedIds => _rejected;

  /// Fewest pieces whose removal leaves no mismatched edge: repeatedly take
  /// the piece with the most bad edges (tie: the one placed last).
  Set<String> _wrongPieceIds() {
    final bad = <(BoardPosition, BoardPosition)>[];
    for (final e in board.entries) {
      final p = e.key, t = e.value;
      final r = board[BoardPosition(p.row, p.col + 1)];
      if (r != null && r.left != t.right) {
        bad.add((p, BoardPosition(p.row, p.col + 1)));
      }
      final d = board[BoardPosition(p.row + 1, p.col)];
      if (d != null && d.top != t.bottom) {
        bad.add((p, BoardPosition(p.row + 1, p.col)));
      }
    }
    int recency(BoardPosition p) =>
        _history.lastIndexWhere((a) => a.tile.id == board[p]!.id);
    final out = <String>{};
    while (bad.isNotEmpty) {
      final deg = <BoardPosition, int>{};
      for (final (a, b) in bad) {
        deg[a] = (deg[a] ?? 0) + 1;
        deg[b] = (deg[b] ?? 0) + 1;
      }
      final pick = deg.keys.reduce((x, y) {
        if (deg[x] != deg[y]) return deg[x]! > deg[y]! ? x : y;
        return recency(x) >= recency(y) ? x : y;
      });
      out.add(board[pick]!.id);
      bad.removeWhere((e) => e.$1 == pick || e.$2 == pick);
    }
    return out;
  }

  /// Send the red pieces back to the Builder (after a short look).
  void throwBackRejected() {
    final ids = _rejected;
    _rejected = {};
    if (ids.isEmpty || !_checked) {
      notifyListeners();
      return;
    }
    board.removeWhere((pos, t) {
      if (!ids.contains(t.id)) return false;
      currentPlayer.addTile(t);
      return true;
    });
    _history.removeWhere((a) => ids.contains(a.tile.id));
    _log('throw', {'ids': ids.toList()});
    if (ids.contains(_selectedBoardTileId)) _selectedBoardTileId = null;
    _checked = false;
    _recalculateBoundaries();
    _updateStatusMessage();
    _updatePositions();
    notifyListeners();
  }

  /// Orientation each piece was dealt in (for the fewest-rotations count).
  final Map<String, CarpetTile> _dealt = {};

  /// Fewest rotations (either direction) that turn each piece on the board
  /// from how it was dealt into how it lies now.
  int minRotations() {
    var total = 0;
    for (final t in board.values) {
      final d = _dealt[t.id];
      if (d == null) continue;
      var best = 0;
      var cur = d;
      for (var k = 0; k < 4; k++) {
        if (cur.top == t.top &&
            cur.right == t.right &&
            cur.bottom == t.bottom &&
            cur.left == t.left) {
          best = k <= 2 ? k : 4 - k;
          break;
        }
        cur = cur.rotateClockwise();
      }
      total += best;
    }
    return total;
  }

  /// A tray piece started being dragged (for pick-to-place timing).
  /// Picking a new piece makes it the current one (Shemer: the rotate
  /// buttons must not stay on the previous piece).
  void pickUpTile(CarpetTile tile) {
    _selectedBoardTileId = null;
    recorder?.onPick(tile.id);
    _track('pick', {'id': tile.id, 'how': 'drag'});
  }

  /// A drag of a tray piece ended without a drop.
  void dropCancelled(CarpetTile tile) {
    if (_selectedTile?.id != tile.id) recorder?.onPickCancelled(tile.id);
    _track('unpick', {'id': tile.id});
  }

  /// The help screen was opened.
  void recordHelpOpened() {
    recorder?.onHelpOpened();
    _track('help');
  }

  /// Shape challenge: the player asked to see the example shape (Shemer:
  /// hidden by default, every look goes into the data).
  void recordExampleShown(Map<String, Object?> data) {
    _log('example', data);
    _track('example', data);
  }

  /// Id of the placed piece selected on the board (red frame + rotate buttons).
  String? _selectedBoardTileId;

  /// Board position of the selected placed piece, if any.
  BoardPosition? get selectedBoardPosition {
    if (_selectedBoardTileId == null) return null;
    for (final e in board.entries) {
      if (e.value.id == _selectedBoardTileId) return e.key;
    }
    return null;
  }

  /// Tap on a placed piece: select it, or deselect if already selected.
  void selectBoardTile(BoardPosition position) {
    final tile = board[position];
    if (tile == null) return;
    // Tapping always makes this piece the current one (no toggling off).
    _selectedBoardTileId = tile.id;
    _selectedTile = null;
    _track('select', {'id': tile.id, 'r': position.row, 'c': position.col});
    _updatePositions();
    notifyListeners();
  }

  /// Every square of the target grid has a piece.
  bool get isGridFull =>
      _targetGridSize > 0 &&
      board.length >= _targetGridSize * _targetGridSize * _boards;

  /// Number of separate grids shown side by side (assessment: two 3×3).
  int _boards = 1;
  int get boards => _boards;

  /// Columns of the whole board, including the empty gap column between grids.
  int get gridCols => _targetGridSize * _boards + (_boards - 1);

  /// The empty column that separates two side-by-side grids.
  bool isGapCol(int col) =>
      _boards > 1 && col % (_targetGridSize + 1) == _targetGridSize;

  bool _inFixedGrid(BoardPosition p) =>
      p.row >= 0 &&
      p.row < _targetGridSize &&
      p.col >= 0 &&
      p.col < gridCols &&
      !isGapCol(p.col);

  /// Full grid with every touching edge matching.
  bool get isSolved => isGridFull && _countMismatches() == 0;

  /// Touching edges whose colors differ.
  int get mismatchCount => _countMismatches();

  /// When set, a single free-practice grid of this size (1-6) with all 36 pieces.
  int? _practiceGridSize;
  int? get practiceGridSize => _practiceGridSize;
  List<CarpetTile> _availablePieces = []; // Pieces available across levels
  bool _levelCompleted = false;

  // Track pieces used in current level for revert functionality
  List<CarpetTile> _previousLevelPieces =
      []; // Snapshot of pieces before current level
  int _previousLevel = 0; // Previous level number (0 = none)

  // === Shape Flow specific ===
  final Set<GeometricShapeType> _completedShapeTypes = {};
  List<DetectedShape> _detectedShapes = [];
  GeometricShapeType? _currentTargetShape;
  int _shapeFlowLevel = 1;

  GameState({
    required this.mode,
    required this.players,
    Map<BoardPosition, CarpetTile>? initialBoard,
  })  : board = initialBoard ?? {},
        score = ScoreSystem(),
        playerScores = players.map((_) => ScoreSystem()).toList(),
        _currentPlayerIndex = 0,
        _gameOver = false,
        _validPositions = [],
        _allAdjacentPositions = [],
        _nextTileId = 0;

  // Getters
  Player get currentPlayer => players[_currentPlayerIndex];
  int get currentPlayerIndex => _currentPlayerIndex;
  CarpetTile? get selectedTile => _selectedTile;
  String? get winner => _winner;
  bool get gameOver => _gameOver;
  String? get message => _message;
  List<BoardPosition> get validPositions => _validPositions;
  List<BoardPosition> get allAdjacentPositions => _allAdjacentPositions;
  PlacementResult? get lastPlacementResult => _lastPlacementResult;
  bool get canUndo => _history.isNotEmpty;

  int get minRow => _minRow;
  int get maxRow => _maxRow;
  int get minCol => _minCol;
  int get maxCol => _maxCol;
  int get targetGridSize => _targetGridSize;

  // Regular Flow getters
  int get currentLevel => _currentLevel;
  int get availablePiecesCount => _availablePieces.length;
  bool get levelCompleted => _levelCompleted;
  bool get canGoToPreviousLevel =>
      _previousLevel > 0 &&
      mode == GameMode.regularFlow &&
      _practiceGridSize == null;

  // Shape Flow getters
  Set<GeometricShapeType> get completedShapeTypes => _completedShapeTypes;
  List<DetectedShape> get detectedShapes => _detectedShapes;
  GeometricShapeType? get currentTargetShape => _currentTargetShape;
  int get shapeFlowLevel => _shapeFlowLevel;

  /// Get the current player's score.
  ScoreSystem get currentScore {
    return playerScores[_currentPlayerIndex];
  }

  /// Initialize a new Regular Flow game.
  static GameState newRegularFlow() {
    final players = [Player(id: 'player_0', name: 'Builder')];
    final state = GameState(mode: GameMode.regularFlow, players: players);

    // Initialize with all 36 pieces
    state._availablePieces = CarpetTile.getBuildTiles()
        .map((t) => t.copyWithId('tile_${state._nextTileId++}'))
        .toList();

    // Start at level 1
    state._initLevel(1);

    return state;
  }

  /// Initialize a single practice grid (1x1 .. 6x6) with all 36 pieces.
  /// With [deal]: exactly these pieces, in this order and orientation (the
  /// same start for another player, see BotScreen).
  static GameState newPractice(int gridSize,
      {int boards = 1, List<CarpetTile>? deal}) {
    final players = [Player(id: 'player_0', name: 'Builder')];
    final state = GameState(mode: GameMode.regularFlow, players: players);
    state._practiceGridSize = gridSize;
    state._boards = boards;
    state._deal = deal;
    state._initPractice();
    return state;
  }

  List<CarpetTile>? _deal;

  void _initPractice() {
    final size = _practiceGridSize!;
    _targetGridSize = size;
    _recordedFull = false;
    _recordedSolved = false;
    _levelCompleted = false;
    _gameOver = false;
    _selectedTile = null;
    _checked = false;
    _availablePieces = _deal != null
        ? List.of(_deal!)
        : CarpetTile.getBuildTiles()
            .map((t) => t.copyWithId('tile_${_nextTileId++}'))
            .toList();
    board.clear();
    _history.clear();
    _recalculateBoundaries();
    currentPlayer.hand.clear();
    _dealt
      ..clear()
      ..addEntries(_availablePieces.map((t) => MapEntry(t.id, t)));
    final pieces = List<CarpetTile>.from(_availablePieces);
    if (_deal == null) pieces.shuffle();
    for (final tile in pieces) {
      currentPlayer.addTile(tile);
    }
    _message = 'Fill the $size×$size grid!';
    _track('start', trackSnapshot());
    _updatePositions();
    notifyListeners();
  }

  /// Put a saved practice board back (see PracticeSave).
  void loadPracticeBoard(
      Map<BoardPosition, CarpetTile> saved, List<CarpetTile> hand) {
    board
      ..clear()
      ..addAll(saved);
    currentPlayer.hand
      ..clear()
      ..addAll(hand);
    _selectedTile = null;
    _checked = false;
    _recalculateBoundaries();
    _updateStatusMessage();
    _updatePositions();
    notifyListeners();
  }

  /// Initialize a new Shape Flow game.
  static GameState newShapeFlow() {
    final players = [Player(id: 'player_0', name: 'Builder')];
    final state = GameState(mode: GameMode.shapeFlow, players: players);

    // Give all 36 build tiles
    final buildTiles = CarpetTile.getBuildTiles();
    for (final tile in buildTiles) {
      players[0].addTile(tile.copyWithId('tile_${state._nextTileId++}'));
    }

    // Start with 2x2 grid and first shape target
    state._shapeFlowLevel = 1;
    state._targetGridSize = 2;
    state._selectNextTargetShape();
    state._updatePositions();

    return state;
  }

  /// Initialize a specific level for Regular Flow.
  void _initLevel(int level, {bool savePreviousState = true}) {
    // Save current state before moving to new level (for revert functionality)
    if (savePreviousState && _currentLevel > 0 && level > _currentLevel) {
      _previousLevel = _currentLevel;
      _previousLevelPieces = List<CarpetTile>.from(_availablePieces);
    }

    _currentLevel = level;
    _levelCompleted = false;
    final config = getLevelConfig(level);
    _targetGridSize = config.gridSize;

    // Reset pieces if needed
    if (config.resetPieces) {
      _availablePieces = CarpetTile.getBuildTiles()
          .map((t) => t.copyWithId('tile_${_nextTileId++}'))
          .toList();
      // When pieces are reset, we can't go back to previous level
      _previousLevel = 0;
      _previousLevelPieces = [];
    }

    // Clear board
    board.clear();
    _history.clear();
    _recalculateBoundaries();

    // Give player pieces from available pool
    currentPlayer.hand.clear();
    final piecesToGive = List<CarpetTile>.from(_availablePieces);
    piecesToGive.shuffle();
    for (final tile in piecesToGive) {
      currentPlayer.addTile(tile);
    }

    _message =
        'Level $level: Fill the ${config.gridDescription} grid! (${_availablePieces.length} pieces)';
    _track('start', trackSnapshot());
    _updatePositions();
    notifyListeners();
  }

  /// Advance to the next level in Regular Flow.
  void _advanceToNextLevel() {
    if (_currentLevel >= totalRegularFlowLevels) {
      _gameOver = true;
      _message = 'Congratulations! You completed all 12 levels!';
      notifyListeners();
      return;
    }

    // Remove used pieces from available pool
    final usedPieceIds = board.values.map((t) => t.id).toSet();
    _availablePieces.removeWhere((t) => usedPieceIds.contains(t.id));

    _initLevel(_currentLevel + 1);
  }

  /// Go back to the previous level to change pieces.
  /// This restores the pieces that were available before the current level.
  void goToPreviousLevel() {
    if (!canGoToPreviousLevel) return;

    // Restore the pieces from before the current level
    _availablePieces = List<CarpetTile>.from(_previousLevelPieces);

    // Go back to previous level
    final targetLevel = _previousLevel;

    // Clear previous state (can't go back further)
    _previousLevel = 0;
    _previousLevelPieces = [];

    // Initialize the previous level with restored pieces
    _initLevel(targetLevel, savePreviousState: false);
    _message = 'Back to Level $targetLevel. Choose different pieces!';
    notifyListeners();
  }

  /// Select the next target shape for Shape Flow.
  void _selectNextTargetShape() {
    final remaining = ShapeDetector.getRemainingShapes(_completedShapeTypes);
    if (remaining.isEmpty) {
      _currentTargetShape = null;
      return;
    }

    // Prioritize shapes by difficulty (easier first)
    final priority = [
      GeometricShapeType.smallTriangle,
      GeometricShapeType.smallDiamond,
      GeometricShapeType.smallRectangle,
      GeometricShapeType.largeDiamond,
      GeometricShapeType.largeTriangle,
      GeometricShapeType.largeRectangle,
      GeometricShapeType.arrow,
    ];

    for (final shape in priority) {
      if (remaining.contains(shape)) {
        _currentTargetShape = shape;

        // Determine grid size based on shape
        // Small shapes (1-2 tiles) use 2x2, larger shapes use 3x3
        if (shape == GeometricShapeType.smallTriangle ||
            shape == GeometricShapeType.smallDiamond ||
            shape == GeometricShapeType.smallRectangle) {
          _targetGridSize = 2;
        } else {
          _targetGridSize = 3;
        }

        _message =
            'Build a ${shape.displayName} and fill the ${_targetGridSize}x$_targetGridSize grid!';
        return;
      }
    }
  }

  /// Select a tile from the current player's hand.
  void selectTile(CarpetTile? tile) {
    if (tile != null) {
      recorder?.onPick(tile.id);
      _track('pick', {'id': tile.id, 'how': 'tap'});
    } else if (_selectedTile != null) {
      recorder?.onPickCancelled(_selectedTile!.id);
      _track('unpick', {'id': _selectedTile!.id});
    }
    _selectedTile = tile;
    if (tile != null) _selectedBoardTileId = null;
    _message = null;
    _lastPlacementResult = null;
    _updatePositions();
    notifyListeners();
  }

  /// Rotate the selected tile clockwise.
  void rotateSelectedTile() {
    if (_selectedTile == null) return;

    final index =
        currentPlayer.hand.indexWhere((t) => t.id == _selectedTile!.id);
    if (index >= 0) {
      final rotated = _selectedTile!.rotateClockwise();
      currentPlayer.hand[index] = rotated;
      _selectedTile = rotated;
      recorder?.onRotate();
      _log('rot', {'id': rotated.id, 'o': orient(rotated)});
      _updatePositions();
      notifyListeners();
    }
  }

  /// Rotate the selected tile counter-clockwise.
  void rotateSelectedTileCounterClockwise() {
    if (_selectedTile == null) return;

    final index =
        currentPlayer.hand.indexWhere((t) => t.id == _selectedTile!.id);
    if (index >= 0) {
      final rotated = _selectedTile!.rotateCounterClockwise();
      currentPlayer.hand[index] = rotated;
      _selectedTile = rotated;
      recorder?.onRotate(counterClockwise: true);
      _log('rot', {'id': rotated.id, 'o': orient(rotated)});
      _updatePositions();
      notifyListeners();
    }
  }

  /// Rotate a tile in the current player's hand.
  void rotateHandTile(CarpetTile tile) {
    final index = currentPlayer.hand.indexWhere((t) => t.id == tile.id);
    if (index >= 0) {
      final rotated = tile.rotateClockwise();
      currentPlayer.hand[index] = rotated;
      recorder?.onRotate();
      _log('rot', {'id': rotated.id, 'o': orient(rotated)});
      notifyListeners();
    }
  }

  /// Check edge match status for a tile at a position.
  Map<int, EdgeMatchStatus> getEdgeMatchStatus(
      CarpetTile tile, BoardPosition position) {
    final status = <int, EdgeMatchStatus>{};

    final neighbors = [
      (position.up, 2, 0), // top edge
      (position.right, 3, 1), // right edge
      (position.down, 0, 2), // bottom edge
      (position.left, 1, 3), // left edge
    ];

    for (final (neighborPos, neighborEdge, ourEdge) in neighbors) {
      final neighbor = board[neighborPos];
      if (neighbor == null) {
        status[ourEdge] = EdgeMatchStatus.noAdjacent;
      } else if (neighbor.getEdgeColor(neighborEdge) ==
          tile.getEdgeColor(ourEdge)) {
        status[ourEdge] = EdgeMatchStatus.matching;
      } else {
        status[ourEdge] = EdgeMatchStatus.mismatched;
      }
    }

    return status;
  }

  /// Count matching edges for a tile at a position.
  (int matching, int total) countMatchingEdges(
      CarpetTile tile, BoardPosition position) {
    int matching = 0;
    int total = 0;

    final neighbors = [
      (position.up, 2, 0),
      (position.right, 3, 1),
      (position.down, 0, 2),
      (position.left, 1, 3),
    ];

    for (final (neighborPos, neighborEdge, ourEdge) in neighbors) {
      final neighbor = board[neighborPos];
      if (neighbor != null) {
        total++;
        if (neighbor.getEdgeColor(neighborEdge) == tile.getEdgeColor(ourEdge)) {
          matching++;
        }
      }
    }

    return (matching, total);
  }

  /// Check if a tile can be placed at a position (strict rules - all edges must match).
  bool canPlaceTileStrict(CarpetTile tile, BoardPosition position) {
    if (board.isEmpty) return true;
    if (board.containsKey(position)) return false;

    final (matching, total) = countMatchingEdges(tile, position);
    return total > 0 && matching == total;
  }

  /// Check if a tile can be placed (mode-aware).
  bool canPlaceTile(CarpetTile tile, BoardPosition position) {
    if (board.containsKey(position)) return false;

    // Fixed grid - allow placing anywhere in the grid
    if (_targetGridSize > 0) {
      return _inFixedGrid(position);
    }

    return canPlaceTileStrict(tile, position);
  }

  /// Get all valid positions for a tile.
  List<BoardPosition> getValidPositions(CarpetTile tile) {
    // Fixed grid modes - return all empty positions in the grid
    if (_targetGridSize > 0) {
      final positions = <BoardPosition>[];
      for (int row = 0; row < _targetGridSize; row++) {
        for (int col = 0; col < gridCols; col++) {
          final pos = BoardPosition(row, col);
          if (_inFixedGrid(pos) && !board.containsKey(pos)) {
            positions.add(pos);
          }
        }
      }
      return positions;
    }

    if (board.isEmpty) {
      return [const BoardPosition(0, 0)];
    }

    final positions = <BoardPosition>[];
    final positionsToCheck = _getAdjacentEmptyPositions();

    for (final pos in positionsToCheck) {
      if (canPlaceTile(tile, pos)) {
        positions.add(pos);
      }
    }

    return positions;
  }

  Set<BoardPosition> _getAdjacentEmptyPositions() {
    final positions = <BoardPosition>{};
    for (final pos in board.keys) {
      for (final neighbor in pos.neighbors) {
        if (!board.containsKey(neighbor)) {
          positions.add(neighbor);
        }
      }
    }
    return positions;
  }

  void _updatePositions() {
    _allAdjacentPositions = _getAdjacentEmptyPositions().toList();

    if (_selectedTile != null) {
      _validPositions = getValidPositions(_selectedTile!);
    } else {
      _validPositions = [];
    }
  }

  /// Place the selected tile at a position.
  bool placeTile(BoardPosition position) {
    if (_selectedTile == null) {
      _message = 'Select a tile first!';
      notifyListeners();
      return false;
    }
    return placeTileAt(_selectedTile!, position);
  }

  /// Place a specific tile at a position (used for drag-and-drop).
  bool placeTileAt(CarpetTile tile, BoardPosition position) {
    if (!canPlaceTile(tile, position)) {
      _track('reject', {
        'id': tile.id,
        'r': position.row,
        'c': position.col,
        'o': orient(tile),
      });
      _message = 'Try another spot!';
      notifyListeners();
      return false;
    }

    // Save for undo
    _history.add(_GameAction(
      tile: tile,
      position: position,
      playerIndex: _currentPlayerIndex,
    ));

    // Calculate score
    final (matching, total) = countMatchingEdges(tile, position);
    _lastPlacementResult = currentScore.addTilePlacement(
      matchingEdges: matching,
      totalAdjacentTiles: total,
    );

    // Place the tile
    board[position] = tile;
    currentPlayer.removeTile(tile);

    // Update board boundaries
    if (position.row < _minRow) _minRow = position.row;
    if (position.row > _maxRow) _maxRow = position.row;
    if (position.col < _minCol) _minCol = position.col;
    if (position.col > _maxCol) _maxCol = position.col;

    // Generate feedback message
    _generatePlacementMessage();

    _log('place', {
      'id': tile.id,
      'r': position.row,
      'c': position.col,
      'o': orient(tile),
    });

    // Handle mode-specific logic
    switch (mode) {
      case GameMode.regularFlow:
        _handleRegularFlowPlacement();
        break;
      case GameMode.shapeFlow:
        _handleShapeFlowPlacement();
        break;
    }

    _selectedTile = null;
    _checked = false;
    // The piece just placed becomes the one the rotate buttons act on.
    _selectedBoardTileId = tile.id;
    _updatePositions();
    recorder?.onPlace(tile.id);
    _recordBoardState();
    notifyListeners();
    return true;
  }

  /// Rotate a tile that is already placed on the board.
  void rotatePlacedTile(BoardPosition position,
      {bool counterClockwise = false}) {
    final tile = board[position];
    if (tile == null) return;

    board[position] = counterClockwise
        ? tile.rotateCounterClockwise()
        : tile.rotateClockwise();
    recorder?.onRotate(counterClockwise: counterClockwise);
    _log('rot', {
      'id': board[position]!.id,
      'o': orient(board[position]!),
      'r': position.row,
      'c': position.col,
    });
    _checked = false;

    // Update message with current status
    _updateStatusMessage();
    _recordBoardState();

    notifyListeners();
  }

  /// Swap or move a tile from one position to another.
  void swapTiles(BoardPosition from, BoardPosition to) {
    if (from == to) return;

    final fromTile = board[from];
    final toTile = board[to];

    if (fromTile == null) return;

    // Perform the swap
    if (toTile != null) {
      board[from] = toTile;
      board[to] = fromTile;
    } else {
      // Just move to empty position
      board.remove(from);
      board[to] = fromTile;
    }
    recorder?.onBoardMove();
    _log('move', {'r': from.row, 'c': from.col, 'r2': to.row, 'c2': to.col});
    _checked = false;

    _updateStatusMessage();
    _recordBoardState();
    notifyListeners();
  }

  /// Replace a tile on the board with a tile from hand.
  /// Take a placed piece off the board and put it back in the builder tray.
  void returnTileToHand(BoardPosition position) {
    final tile = board.remove(position);
    if (tile == null) return;
    recorder?.onBackToBuilder();
    _log('back', {'id': tile.id, 'r': position.row, 'c': position.col});
    currentPlayer.addTile(tile);
    _history.removeWhere((a) => a.tile.id == tile.id);
    _levelCompleted = false;
    _selectedTile = null;
    _checked = false;
    _lastPlacementResult = null;
    _recalculateBoundaries();
    _updateStatusMessage();
    _updatePositions();
    notifyListeners();
  }

  void replaceTile(CarpetTile handTile, BoardPosition position) {
    final boardTile = board[position];
    if (boardTile == null) return;

    // Remove hand tile from player's hand
    currentPlayer.removeTile(handTile);

    // Put board tile back in player's hand
    currentPlayer.addTile(boardTile);

    // Put hand tile on the board
    board[position] = handTile;

    // Clear selection
    _selectedTile = null;
    _checked = false;
    _selectedBoardTileId = handTile.id;
    recorder?.onPlace(handTile.id, replacement: true);
    _log('place', {
      'id': handTile.id,
      'r': position.row,
      'c': position.col,
      'o': orient(handTile),
      'out': boardTile.id,
    });

    _updateStatusMessage();
    _updatePositions();
    _recordBoardState();
    notifyListeners();
  }

  void _updateStatusMessage() {
    if (_targetGridSize > 0) {
      final target = _targetGridSize * _targetGridSize * _boards;
      final tilesPlaced = board.length;
      final tilesNeeded = target - tilesPlaced;
      if (tilesNeeded > 0) {
        final mismatches = _countMismatches();
        if (mismatches > 0) {
          _message =
              '$tilesNeeded to go - $mismatches mismatch${mismatches == 1 ? '' : 'es'}';
        } else {
          _message =
              '$tilesNeeded more tile${tilesNeeded == 1 ? '' : 's'} to go!';
        }
      } else {
        // Grid is full - check if level can now be completed (after fixing mismatches)
        _checkLevelCompletion();
      }
    }
  }

  /// Check if the current level is complete (grid full with 0 mismatches).
  void _checkLevelCompletion() {
    if (mode != GameMode.regularFlow) return;
    if (_levelCompleted) return; // Already completed, don't re-trigger

    final mismatches = _countMismatches();
    if (mismatches == 0) {
      // Level complete! Perfect match - advance to next level
      _levelCompleted = true;
      if (_practiceGridSize != null) {
        _gameOver = true;
        _message = '$_targetGridSize×$_targetGridSize complete! Perfect match!';
        return;
      }
      _message = 'Level $_currentLevel complete! Perfect match!';

      // Advance to next level after a short delay
      Future.delayed(const Duration(milliseconds: 1500), () {
        _advanceToNextLevel();
      });
    } else {
      // Still has mismatches
      _message =
          'Grid full but $mismatches mismatch${mismatches == 1 ? '' : 'es'}! Fix to continue.';
    }
  }

  void _generatePlacementMessage() {
    if (_lastPlacementResult == null) return;

    final result = _lastPlacementResult!;
    if (result.hasAchievements) {
      _message = result.newAchievements.join(' ');
    } else if (result.isPerfectMatch) {
      _message = 'Perfect match! +${result.pointsEarned} points';
    } else if (result.matchingEdges > 0) {
      _message = 'Nice! +${result.pointsEarned} points';
    } else {
      _message = '+${result.pointsEarned} points';
    }
  }

  /// Handle placement in Regular Flow mode.
  void _handleRegularFlowPlacement() {
    final target = _targetGridSize * _targetGridSize * _boards;
    final tilesPlaced = board.length;
    final tilesNeeded = target - tilesPlaced;

    if (tilesNeeded <= 0) {
      // Grid is full - check if level is complete
      _checkLevelCompletion();
    } else {
      _levelCompleted = false;
      final mismatches = _countMismatches();
      if (mismatches > 0) {
        _message =
            '$tilesNeeded to go - $mismatches mismatch${mismatches == 1 ? '' : 'es'}';
      } else {
        _message =
            '$tilesNeeded more tile${tilesNeeded == 1 ? '' : 's'} to go!';
      }
    }
  }

  /// Handle placement in Shape Flow mode.
  void _handleShapeFlowPlacement() {
    // Detect shapes on the board
    _detectedShapes = ShapeDetector.detectAllShapes(board);

    // Check if target shape is completed
    bool targetShapeCompleted = false;
    for (final shape in _detectedShapes) {
      if (shape.type == _currentTargetShape &&
          !_completedShapeTypes.contains(shape.type)) {
        targetShapeCompleted = true;
        break;
      }
    }

    // Check if grid is full
    final target = _targetGridSize * _targetGridSize * _boards;
    final tilesPlaced = board.length;
    final gridFull = tilesPlaced >= target;

    if (gridFull) {
      final mismatches = _countMismatches();

      if (targetShapeCompleted) {
        // Success! Shape completed AND grid is full
        _completedShapeTypes.add(_currentTargetShape!);
        _shapeFlowLevel++;

        // Check if all shapes are completed
        if (_completedShapeTypes.length == GeometricShapeType.values.length) {
          _gameOver = true;
          _message = 'Amazing! You completed all shapes!';
          return;
        }

        // Return tiles to hand and select next shape
        _returnTilesToHand();
        _selectNextTargetShape();
        _track('start', trackSnapshot());
        _message =
            '${_currentTargetShape?.displayName ?? "Shape"} complete! (${_completedShapeTypes.length}/7) - Now: Build a ${_currentTargetShape?.displayName}!';
      } else {
        // Grid full but target shape not completed
        _message =
            'Grid full but ${_currentTargetShape?.displayName} not found! $mismatches mismatch${mismatches == 1 ? '' : 'es'}. Try rearranging!';
      }
    } else {
      // Grid not full yet
      final tilesNeeded = target - tilesPlaced;
      if (targetShapeCompleted) {
        _message =
            '${_currentTargetShape?.displayName} found! Fill ${tilesNeeded} more tile${tilesNeeded == 1 ? '' : 's'}!';
      } else {
        _message =
            'Build ${_currentTargetShape?.displayName}! $tilesNeeded tile${tilesNeeded == 1 ? '' : 's'} to go.';
      }
    }
  }

  void _returnTilesToHand() {
    for (final tile in board.values) {
      currentPlayer.addTile(tile);
    }
    board.clear();
    _history.clear();
    _recalculateBoundaries();
  }

  /// Count the number of mismatched edges in the current board.
  int _countMismatches() {
    int mismatches = 0;
    for (final entry in board.entries) {
      final position = entry.key;
      final tile = entry.value;
      final status = getEdgeMatchStatus(tile, position);
      for (final edgeStatus in status.values) {
        if (edgeStatus == EdgeMatchStatus.mismatched) {
          mismatches++;
        }
      }
    }
    // Each mismatch is counted twice (once from each tile), so divide by 2
    return mismatches ~/ 2;
  }

  /// Undo the last placement.
  void undo() {
    if (_history.isEmpty) return;

    final action = _history.removeLast();
    board.remove(action.position);
    players[action.playerIndex].addTile(action.tile);
    _currentPlayerIndex = action.playerIndex;
    _track('start', {'why': 'undo', ...trackSnapshot()});

    // Recalculate boundaries
    _recalculateBoundaries();
    _updatePositions();
    _message = 'Undone!';
    _lastPlacementResult = null;
    notifyListeners();
  }

  void _recalculateBoundaries() {
    if (board.isEmpty) {
      _minRow = _maxRow = _minCol = _maxCol = 0;
      return;
    }

    _minRow = board.keys.map((p) => p.row).reduce((a, b) => a < b ? a : b);
    _maxRow = board.keys.map((p) => p.row).reduce((a, b) => a > b ? a : b);
    _minCol = board.keys.map((p) => p.col).reduce((a, b) => a < b ? a : b);
    _maxCol = board.keys.map((p) => p.col).reduce((a, b) => a > b ? a : b);
  }

  /// Restart the game.
  void restart() {
    board.clear();
    _currentPlayerIndex = 0;
    _selectedTile = null;
    _checked = false;
    _winner = null;
    _gameOver = false;
    _message = null;
    _validPositions = [];
    _allAdjacentPositions = [];
    _lastPlacementResult = null;
    _history.clear();
    _minRow = _maxRow = _minCol = _maxCol = 0;

    score.reset();
    for (final ps in playerScores) {
      ps.reset();
    }

    _nextTileId = 0;

    // Mode-specific restart
    if (_practiceGridSize != null) {
      _initPractice();
    } else if (mode == GameMode.regularFlow) {
      _currentLevel = 1;
      _levelCompleted = false;
      _previousLevel = 0;
      _previousLevelPieces = [];
      _availablePieces = CarpetTile.getBuildTiles()
          .map((t) => t.copyWithId('tile_${_nextTileId++}'))
          .toList();
      _initLevel(1, savePreviousState: false);
    } else if (mode == GameMode.shapeFlow) {
      _completedShapeTypes.clear();
      _detectedShapes = [];
      _shapeFlowLevel = 1;

      // Reset tiles
      for (final player in players) {
        player.hand.clear();
      }
      final buildTiles = CarpetTile.getBuildTiles();
      for (final tile in buildTiles) {
        players[0].addTile(tile.copyWithId('tile_${_nextTileId++}'));
      }

      _targetGridSize = 2;
      _selectNextTargetShape();
      _track('start', trackSnapshot());
      _updatePositions();
    }

    notifyListeners();
  }

  /// Skip to a specific level (for testing/debugging).
  void skipToLevel(int level) {
    if (mode != GameMode.regularFlow) return;
    if (level < 1 || level > totalRegularFlowLevels) return;

    // Clear previous level tracking when skipping
    _previousLevel = 0;
    _previousLevelPieces = [];
    _initLevel(level, savePreviousState: false);
  }
}

/// Represents an action for undo support.
class _GameAction {
  final CarpetTile tile;
  final BoardPosition position;
  final int playerIndex;

  _GameAction({
    required this.tile,
    required this.position,
    required this.playerIndex,
  });
}
