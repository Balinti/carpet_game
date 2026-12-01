import 'package:flutter/material.dart';

import '../assessment/assessment.dart';
import '../l10n/app_localizations.dart';
import '../widgets/visual_style.dart';
import 'bot_screen.dart';

/// Every finished assessment, newest first; a report can be opened again any
/// time (Shemer: "the report disappeared, it should stay").
class ResultsScreen extends StatefulWidget {
  final AssessmentStore store;
  const ResultsScreen({super.key, required this.store});

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  late Future<List<AssessmentResult>> _all = widget.store.all();

  static String date(DateTime d) {
    final l = d.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.day}/${l.month}/${l.year}  ${two(l.hour)}:${two(l.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final st = VisualStyle.current.isClassic
        ? VisualStyle.soft3d
        : VisualStyle.current;
    final he = AppLocalizations.of(context).language == AppLanguage.hebrew;
    String t(String h, String e) => he ? h : e;
    Widget message(String s, {bool retry = false}) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(s,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: st.onTray, fontSize: 17)),
            ),
            if (retry)
              FilledButton(
                onPressed: () => setState(() {
                  _all = widget.store.all();
                }),
                child: Text(t('נסו שוב', 'Try again')),
              ),
          ]),
        );
    return _Page(
      title: t('הדוחות שלי', 'My reports'),
      child: FutureBuilder<List<AssessmentResult>>(
        future: _all,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return message(
                t('לא הצלחנו לטעון את הדוחות.', 'Could not load the reports.'),
                retry: true);
          }
          final all = snap.data!;
          if (all.isEmpty) {
            return message(t('עדיין אין דוחות. אחרי ההערכה הדוח יופיע כאן.',
                'No reports yet. After the assessment the report appears here.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: all.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final r = all[i];
              final ms =
                  r.rounds.fold<int>(0, (s, m) => s + (m.durationMs ?? 0));
              final solved = r.rounds.where((m) => m.solved).length;
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Material(
                    color: st.trayCard,
                    borderRadius: BorderRadius.circular(16),
                    child: ListTile(
                      key: ValueKey('result_$i'),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 6),
                      leading: Icon(Icons.insights_rounded,
                          color: AssessmentReport.roundColor(st, i), size: 32),
                      title: Text(date(r.startedAt),
                          style: TextStyle(
                              color: st.onTray, fontWeight: FontWeight.w800)),
                      subtitle: Text(
                          t('$solved מתוך ${r.rounds.length} שלבים · ${AssessmentReport.formatDuration(ms)}',
                              '$solved of ${r.rounds.length} rounds · ${AssessmentReport.formatDuration(ms)}'),
                          style: TextStyle(
                              color: st.onTray.withValues(alpha: 0.75))),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => SavedReportScreen(result: r)),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// One saved report, and the bot on the same boards.
class SavedReportScreen extends StatelessWidget {
  final AssessmentResult result;
  const SavedReportScreen({super.key, required this.result});

  @override
  Widget build(BuildContext context) {
    final he = AppLocalizations.of(context).language == AppLanguage.hebrew;
    return _Page(
      title: _ResultsScreenState.date(result.startedAt),
      action: FilledButton.icon(
        key: const ValueKey('compare_bot'),
        icon: const Icon(Icons.smart_toy_rounded),
        label: Text(he ? 'השוואה לבוט' : 'Compare with the bot'),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => BotScreen(player: result)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Center(child: AssessmentSummary(result: result)),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? action;
  const _Page({required this.title, required this.child, this.action});

  @override
  Widget build(BuildContext context) {
    final st = VisualStyle.current.isClassic
        ? VisualStyle.soft3d
        : VisualStyle.current;
    final he = AppLocalizations.of(context).language == AppLanguage.hebrew;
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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back, color: st.onTray),
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  Expanded(
                    child: Text(title,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: st.onTray,
                            fontSize: 18,
                            fontWeight: FontWeight.w900)),
                  ),
                  if (action != null) action!,
                ]),
              ),
              Expanded(child: child),
            ]),
          ),
        ),
      ),
    );
  }
}
