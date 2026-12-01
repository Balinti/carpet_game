import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'assessment_models.dart';

/// Where finished assessments are kept. A Firestore implementation can be
/// added later next to [LocalAssessmentStore].
abstract class AssessmentStore {
  Future<void> save(AssessmentResult r);
  Future<List<AssessmentResult>> all();
}

/// Keeps every result on this device first, then on the server, so a report
/// is never lost when the network fails or the page reloads.
class SyncedAssessmentStore implements AssessmentStore {
  final String uid;
  final AssessmentStore local, remote;
  final Duration timeout;

  SyncedAssessmentStore(this.uid,
      {required this.remote,
      AssessmentStore? local,
      this.timeout = const Duration(seconds: 10)})
      : local = local ?? LocalAssessmentStore();

  @override
  Future<void> save(AssessmentResult r) async {
    final mine = r.copyWith(userId: uid);
    try {
      await local.save(mine);
    } catch (_) {}
    await remote.save(mine);
  }

  /// Newest first. Results the server misses are sent again.
  @override
  Future<List<AssessmentResult>> all() async {
    final byId = <String, AssessmentResult>{};
    try {
      for (final r in await local.all()) {
        if (r.userId == uid) byId[r.id] = r;
      }
    } catch (_) {}
    try {
      final server = {
        for (final r in await remote.all().timeout(timeout)) r.id: r
      };
      for (final r in byId.values) {
        if (!server.containsKey(r.id)) {
          remote.save(r).then((_) {}, onError: (_) {});
        }
      }
      byId.addAll(server);
    } catch (_) {
      // Offline: what this device has. Nothing at all = report the problem.
      if (byId.isEmpty) rethrow;
    }
    return byId.values.toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
  }
}

/// Stores results on the device as a list of JSON strings.
class LocalAssessmentStore implements AssessmentStore {
  static const String prefsKey = 'assessment_results_v1';

  final Future<SharedPreferences> Function() _prefs;

  LocalAssessmentStore({Future<SharedPreferences> Function()? prefs})
      : _prefs = prefs ?? SharedPreferences.getInstance;

  @override
  Future<void> save(AssessmentResult r) async {
    final p = await _prefs();
    final list = List<String>.from(p.getStringList(prefsKey) ?? const []);
    // Same id saved again replaces the earlier copy.
    list.removeWhere((s) {
      try {
        return (jsonDecode(s) as Map)['id'] == r.id;
      } catch (_) {
        return false;
      }
    });
    list.add(jsonEncode(r.toJson()));
    await p.setStringList(prefsKey, list);
  }

  @override
  Future<List<AssessmentResult>> all() async {
    final p = await _prefs();
    final out = <AssessmentResult>[];
    for (final s in p.getStringList(prefsKey) ?? const <String>[]) {
      try {
        out.add(AssessmentResult.fromJson(
            Map<String, dynamic>.from(jsonDecode(s) as Map)));
      } catch (_) {
        // Skip corrupt entries.
      }
    }
    return out;
  }
}
