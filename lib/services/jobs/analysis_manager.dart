import 'package:flutter/foundation.dart';

import '../../models/analysis_mode.dart';
import '../../models/audio_analysis.dart';
import '../../models/video_project.dart';
import '../analysis_pipeline.dart';
import '../background/background_work.dart';
import '../project_store.dart';
import '../proposals.dart';
import '../transcription_service.dart' show TranscriptionProgress;

/// Une analyse en cours (ou qui vient de finir) pour un projet.
class AnalysisJob {
  AnalysisJob(this.project, this.mode);

  final VideoProject project;
  final AnalysisMode mode;
  TranscriptionProgress? progress;

  /// Phrases reçues pendant la transcription (affichage en direct).
  final List<TranscriptSegment> liveSegments = [];
  bool running = true;
  String? error;
  AnalysisTimings? timings;
}

/// Fait tourner les analyses indépendamment des écrans : on peut quitter
/// le lecteur, changer d'onglet ou mettre l'app en arrière-plan, l'analyse
/// continue et son résultat est sauvegardé dans le projet.
class AnalysisManager extends ChangeNotifier {
  AnalysisManager._();

  static final AnalysisManager instance = AnalysisManager._();

  final Map<String, AnalysisJob> _jobs = {};

  AnalysisJob? jobFor(String projectId) => _jobs[projectId];

  bool isRunning(String projectId) => _jobs[projectId]?.running ?? false;

  bool get anyRunning => _jobs.values.any((j) => j.running);

  Future<void> start(VideoProject project, Duration videoDuration) async {
    if (isRunning(project.id)) return;
    final mode = project.analysisMode;
    final job = _jobs[project.id] = AnalysisJob(project, mode);
    final title = 'Analyse de « ${project.name} »';
    notifyListeners();
    await BackgroundWork.begin(title);

    try {
      final result = await runAnalysis(
        mode: mode,
        path: project.path,
        bytes: project.bytes,
        videoName: project.name,
        videoDuration: videoDuration,
        onProgress: (p) {
          job.progress = p;
          notifyListeners();
          BackgroundWork.update(
            title,
            p.fraction == null
                ? p.message
                : '${p.message} (${(p.fraction! * 100).round()} %)',
          );
        },
        onSegment: (s) {
          job.liveSegments.add(s);
          notifyListeners();
        },
      );
      project
        ..duration = videoDuration
        ..transcript = result.transcript
        ..loudness = result.loudness
        ..loudnessWindow = result.loudnessWindow
        ..signals = result.signals
        ..events = result.events
        ..analyzedWith = mode;
      job.progress = const TranscriptionProgress('Recherche des moments forts…');
      notifyListeners();
      computeProposals(project, videoDuration);
      ProjectStore.instance.changed(project);
      job.timings = result.timings;
      await BackgroundWork.end('Analyse terminée : « ${project.name} »');
    } catch (e) {
      job.error = e.toString();
      await BackgroundWork.end('Analyse interrompue : « ${project.name} »');
    } finally {
      job.running = false;
      notifyListeners();
    }
  }
}
