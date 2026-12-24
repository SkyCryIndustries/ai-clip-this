import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_whisper_ggml/flutter_whisper.dart';

import '../models/audio_analysis.dart';
import 'audio_chunker.dart';
import 'gpu/gpu_policy.dart';
import 'vad_model.dart';
import 'word_timing.dart';

/// Où en est la transcription, pour l'afficher à l'écran.
class TranscriptionProgress {
  const TranscriptionProgress(this.message, [this.fraction]);

  final String message;

  /// Entre 0 et 1, ou `null` si la durée est inconnue.
  final double? fraction;
}

abstract class TranscriptionService {
  /// [audio] : le son en 16 kHz mono, lu au fur et à mesure.
  Future<List<TranscriptSegment>> transcribe({
    required Stream<Float32List> audio,
    Duration? videoDuration,
    String language = 'auto',
    void Function(TranscriptionProgress progress)? onProgress,
    void Function(TranscriptSegment segment)? onSegment,
  });
}

/// Transcription 100 % sur l'appareil avec whisper.cpp.
///
/// Pour aller vite sans rien perdre :
/// - l'audio est donné à Whisper par gros blocs (~10 min) coupés dans un
///   silence : Whisper enchaîne ses fenêtres de 30 s sans trancher de mot,
///   et ne calcule pas de vide inutile ;
/// - Silero VAD repère les passages où quelqu'un parle : les silences et
///   la musique ne sont pas envoyés au modèle, les horodatages restent
///   ceux de la vidéo.
class LocalTranscriptionService implements TranscriptionService {
  /// Whisper large-v3-turbo quantifié : environ 570 Mo, téléchargé une
  /// seule fois puis gardé sur l'appareil. C'est le modèle le plus précis
  /// disponible à cette taille (qualité proche de large-v3, bien meilleur
  /// que small en français), et il reste plus rapide que medium.
  /// Règle du projet : la qualité passe avant la vitesse.
  static const WhisperModel model = WhisperModels.largeV3TurboQ5_0;

  /// Détecteur de parole Silero (licence MIT, 0,9 Mo), embarqué dans l'app.
  static const vadAsset = 'assets/models/ggml-silero-v5.1.2.bin';

  @override
  Future<List<TranscriptSegment>> transcribe({
    required Stream<Float32List> audio,
    Duration? videoDuration,
    String language = 'auto',
    void Function(TranscriptionProgress progress)? onProgress,
    void Function(TranscriptSegment segment)? onSegment,
  }) async {
    final whisper = await _loadModel(onProgress);

    try {
      final vadPath = await resolveVadModel(vadAsset);
      final chunker = AudioChunker();
      final segments = <TranscriptSegment>[];
      var chunkStart = Duration.zero;
      var detectedLanguage = language;
      var lastText = '';

      Future<void> run(Float32List samples) async {
        if (samples.isEmpty) return;
        final offset = chunkStart;
        final length = Duration(microseconds: samples.length * 1000000 ~/ 16000);

        void report(int percent) {
          final total = videoDuration ?? Duration.zero;
          final done = offset + length * (percent / 100);
          onProgress?.call(TranscriptionProgress(
            total > Duration.zero
                ? 'Transcription : ${formatClock(done)} / ${formatClock(total)}'
                : 'Transcription : ${formatClock(done)}',
            total > Duration.zero
                ? (done.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0)
                : null,
          ));
        }

        report(0);
        final result = await whisper.transcribe(
          samples,
          config: WhisperTranscribeConfig(
            language: detectedLanguage,
            threads: whisperThreads(),
            tokenTimestamps: true,
            // La fin du bloc précédent sert de contexte : orthographe des
            // noms et ponctuation cohérentes d'un bloc à l'autre.
            initialPrompt: lastText.isEmpty ? null : lastText,
            vad: vadPath == null
                ? null
                : WhisperVadConfig(
                    modelPath: vadPath,
                    // Marge autour de chaque passage parlé : aucun début
                    // ou fin de mot n'est rogné.
                    speechPadding: const Duration(milliseconds: 250),
                    minimumSilenceDuration: const Duration(milliseconds: 500),
                  ),
          ),
          onProgress: report,
        );

        // Une fois la langue détectée, on la garde pour les blocs suivants.
        if (detectedLanguage == 'auto' && result.language.isNotEmpty) {
          detectedLanguage = result.language;
        }

        for (final segment in result.segments) {
          final text = segment.text.trim();
          if (text.isEmpty) continue;
          final start = offset + segment.start;
          final end = offset + segment.end;
          final item = TranscriptSegment(
            start: start,
            end: end,
            text: text,
            words: timeWords(
              text: text,
              start: start,
              end: end,
              tokens: [
                for (final t in segment.tokens)
                  TimedToken(t.text, offset + t.start, offset + t.end),
              ],
            ),
          );
          segments.add(item);
          onSegment?.call(item);
        }
        if (segments.isNotEmpty) {
          final tail = segments.last.text;
          lastText = tail.length > 200 ? tail.substring(tail.length - 200) : tail;
        }
        chunkStart = offset + length;
      }

      onProgress?.call(const TranscriptionProgress('Transcription…'));
      await for (final samples in audio) {
        for (final block in chunker.add(samples)) {
          await run(block);
        }
      }
      await run(chunker.finish());

      return segments;
    } finally {
      // Arrivé ici, l'app n'a pas planté : l'essai est terminé.
      if (_onGpu) await GpuPolicy.trialSucceeded();
    }
  }

  // --- Modèle ---------------------------------------------------------------

  /// Le modèle reste chargé entre deux analyses : la deuxième démarre tout
  /// de suite (le chargement de 570 Mo prend plusieurs secondes).
  static FlutterWhisper? _cached;
  static bool _onGpu = false;

  /// Temps du dernier chargement (affiché à la fin de l'analyse).
  static Duration lastLoadTime = Duration.zero;

  /// `true` si la dernière analyse a utilisé la carte graphique.
  static bool get usingGpu => _onGpu;

  static Future<FlutterWhisper> _loadModel(
    void Function(TranscriptionProgress progress)? onProgress,
  ) async {
    final cached = _cached;
    if (cached != null) {
      lastLoadTime = Duration.zero;
      return cached;
    }
    onProgress?.call(const TranscriptionProgress('Préparation du modèle…'));
    final watch = Stopwatch()..start();

    Future<FlutterWhisper> load(bool gpu) => FlutterWhisper.loadModel(
          model: model,
          config: WhisperModelConfig(useGpu: gpu),
          onDownloadProgress: (p) => onProgress?.call(TranscriptionProgress(
            'Téléchargement du modèle (une seule fois) : ${p.percent} %',
            p.fraction,
          )),
        );

    FlutterWhisper whisper;
    if (await GpuPolicy.shouldUseGpu()) {
      try {
        await GpuPolicy.beginTrial();
        whisper = await load(true);
        _onGpu = true;
      } catch (_) {
        // Carte graphique refusée : processeur.
        await GpuPolicy.trialSucceeded();
        whisper = await load(false);
        _onGpu = false;
      }
    } else {
      whisper = await load(false);
      _onGpu = false;
    }
    lastLoadTime = watch.elapsed;
    return _cached = whisper;
  }

  /// Libère le modèle (changement de réglage carte graphique).
  static Future<void> unload() async {
    final cached = _cached;
    _cached = null;
    await cached?.dispose();
  }
}

/// Nombre de threads pour Whisper. Ordinateur : un par cœur physique
/// (environ la moitié des processeurs logiques), au moins 4. Téléphone :
/// 0 = réglage du moteur (4, ses cœurs rapides), le plus efficace.
int whisperThreads() {
  if (kIsWeb) return 0;
  if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
    return (Platform.numberOfProcessors ~/ 2).clamp(4, 16);
  }
  return 0;
}

String formatClock(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '${d.inMinutes}:$s';
}
