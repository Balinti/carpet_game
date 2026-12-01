import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'game_state.dart';

/// Sends every move of one play session to Firestore while it happens, in
/// every mode, finished or not: `users/{uid}/plays/{sid}_{n}`.
///
/// Moves are sent in small chunks (not one write per move) to stay inside
/// Firestore's daily write quota. Each move has `t` (ms since the session
/// started) and `at` (device clock, epoch ms); each chunk also has the server
/// time. The first move of a session is 'start' with the board and tray, so
/// the session can be replayed.
class MoveTracker {
  MoveTracker({
    required this.write,
    required this.info,
    DateTime Function()? now,
    this.maxMoves = 25,
    this.maxWait = const Duration(seconds: 4),
  }) : _now = now ?? DateTime.now {
    _startedAt = _now();
    // Not 1 << 32: that is 0 in the browser and nextInt(0) throws.
    sid = '${_startedAt.millisecondsSinceEpoch}'
        '${math.Random().nextInt(0x7fffffff).toRadixString(36)}';
  }

  /// Stores one chunk. Errors are ignored: tracking never blocks play.
  final Future<void> Function(String id, Map<String, Object?> data) write;

  /// Mode, grid size and number of boards.
  final Map<String, Object?> info;
  final int maxMoves;
  final Duration maxWait;
  final DateTime Function() _now;

  late final DateTime _startedAt;
  late final String sid;
  final List<Map<String, Object?>> _pending = [];
  int _chunk = 0;
  int _move = 0;
  Timer? _timer;
  GameState? _game;

  /// For the signed-in user; null when nobody is signed in.
  static MoveTracker? forUser(Map<String, Object?> info) {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return null;
      final plays = FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('plays');
      return MoveTracker(
        info: {'uid': uid, ...info},
        write: (id, data) => plays
            .doc(id)
            .set({...data, 'savedAt': FieldValue.serverTimestamp()}),
      );
    } catch (_) {
      return null;
    }
  }

  void attach(GameState game) {
    _game = game;
    game.onTrack = add;
    add('start', game.trackSnapshot());
  }

  void add(String kind, Map<String, Object?> data) {
    final now = _now();
    _pending.add({
      ...data,
      'n': _move++,
      't': now.difference(_startedAt).inMilliseconds,
      'at': now.millisecondsSinceEpoch,
      'k': kind,
    });
    if (_pending.length >= maxMoves) {
      flush();
    } else {
      _timer ??= Timer(maxWait, flush);
    }
  }

  /// Send what is waiting (also when the app goes to the background).
  void flush() {
    _timer?.cancel();
    _timer = null;
    if (_pending.isEmpty) return;
    final moves = List.of(_pending);
    _pending.clear();
    final n = _chunk++;
    try {
      write('${sid}_${n.toString().padLeft(4, '0')}', {
        ...info,
        'sid': sid,
        'chunk': n,
        'startedAt': _startedAt.toUtc().toIso8601String(),
        'moves': moves,
      }).then((_) {}, onError: (_) {});
    } catch (_) {}
  }

  void dispose() {
    if (_game?.onTrack == add) _game!.onTrack = null;
    _game = null;
    flush();
  }
}
