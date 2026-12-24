import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../project_store.dart';
import '../quick_exit.dart';
import 'app_version.dart';
import 'update_service.dart';

UpdateService createUpdateService() => _NativeUpdateService();

class _NativeUpdateService implements UpdateService {
  @override
  bool get supported => Platform.isWindows || Platform.isAndroid;

  @override
  String get installLabel => Platform.isWindows
      ? 'Installer et redémarrer'
      : 'Installer la mise à jour';

  @override
  Future<String?> lastUpdateProblem() async {
    if (!Platform.isWindows) return null;
    try {
      final temp = await getTemporaryDirectory();
      final log = File('${temp.path}\\ai_clip_this_update\\update.log');
      if (!log.existsSync()) return null;
      final text = await log.readAsString();
      return text.contains('ECHEC') ? text.trim() : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<UpdateCheck> check() async {
    final client = HttpClient()..userAgent = 'AI-Clip-This';
    try {
      final release = await _getJson(client,
          'https://api.github.com/repos/$updateRepo/releases/tags/$updateTag');
      if (release == null) {
        return const UpdateUnavailable(
            'Impossible de joindre la page des mises à jour (dépôt privé ou '
            'pas encore de version publiée).');
      }
      final list = (release['assets'] as List? ?? const [])
          .cast<Map<String, dynamic>>();
      final assets = <String, String>{
        for (final a in list)
          (a['name'] as String): (a['browser_download_url'] as String),
      };
      final sizes = <String, int>{
        for (final a in list) (a['name'] as String): (a['size'] as num).toInt(),
      };
      final versionUrl = assets['version.json'];
      if (versionUrl == null) {
        return const UpdateUnavailable('Aucune version publiée pour l’instant.');
      }
      final version = await _getJson(client, versionUrl);
      final build = (version?['build'] as num?)?.toInt() ?? 0;
      if (build <= buildNumber) return const UpToDate();

      // Le fichier de cet appareil doit être entièrement en ligne et
      // correspondre à l'annonce (sinon la publication est en cours).
      final name = Platform.isWindows
          ? 'AI-Clip-This-Windows.zip'
          : 'AI-Clip-This-Android.apk';
      final expected =
          (version?['files'] as Map<String, dynamic>?)?[name] as Map?;
      if (expected == null ||
          !assets.containsKey(name) ||
          sizes[name] != (expected['size'] as num?)?.toInt()) {
        return const UpdateUnavailable(
            'Une nouvelle version est en cours de publication. '
            'Réessaie dans quelques minutes.');
      }
      return UpdateAvailable(AvailableUpdate(
        expectedSha256: expected['sha256'] as String?,
        expectedSize: (expected['size'] as num?)?.toInt(),
        build: build,
        windowsZip: assets['AI-Clip-This-Windows.zip'],
        androidApk: assets['AI-Clip-This-Android.apk'],
        pageUrl: release['html_url'] as String? ??
            'https://github.com/$updateRepo/releases',
      ));
    } on SocketException {
      return const UpdateUnavailable('Pas de connexion Internet.');
    } catch (e) {
      return UpdateUnavailable('Vérification impossible : $e');
    } finally {
      client.close();
    }
  }

  @override
  Future<void> install(
    AvailableUpdate update, {
    void Function(double progress, String message)? onProgress,
  }) async {
    if (Platform.isAndroid) {
      final url = update.androidApk;
      if (url == null) {
        await launchUrl(Uri.parse(update.pageUrl),
            mode: LaunchMode.externalApplication);
        return;
      }
      // Android : l'app télécharge l'APK elle-même puis ouvre directement
      // l'installateur du système. Android demande une seule confirmation
      // (« Installer ») : c'est obligatoire pour toute app hors Play Store.
      final apk = await _obtain(update, url, 0.9, onProgress);
      onProgress?.call(1, 'Ouverture de l’installation…');
      final result = await OpenFilex.open(
        apk.path,
        type: 'application/vnd.android.package-archive',
      );
      if (result.type != ResultType.done) {
        throw Exception(
            'Android n’a pas ouvert l’installation (${result.message}). '
            'Autorise AI Clip This à installer des applis inconnues, puis '
            'réessaie.');
      }
      return;
    }
    if (!Platform.isWindows || update.windowsZip == null) {
      throw Exception('Pas de fichier Windows dans cette version.');
    }

    // 1. Téléchargement (ou fichier déjà là).
    final work = await _workDir();
    final zip = await _obtain(update, update.windowsZip!, 0.85, onProgress);

    // 2. Décompression (outil intégré à Windows).
    onProgress?.call(0.92, 'Décompression…');
    final unpacked = Directory('${work.path}\\new');
    if (unpacked.existsSync()) unpacked.deleteSync(recursive: true);
    final expand = await Process.run('powershell', [
      '-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command',
      "Expand-Archive -LiteralPath '${zip.path}' "
          "-DestinationPath '${unpacked.path}' -Force",
    ]);
    if (expand.exitCode != 0) {
      throw Exception('Décompression impossible : ${expand.stderr}');
    }

    // 3. Un petit script (cmd, présent sur tous les Windows) attend la
    //    fermeture de l'app, remplace ses fichiers, puis la relance. Il
    //    écrit ce qu'il fait dans update.log.
    final exe = Platform.resolvedExecutable;
    final installDir = File(exe).parent.path;
    final log = '${work.path}\\update.log';
    final script = File('${work.path}\\install.cmd');
    script.writeAsStringSync([
      '@echo off',
      'chcp 65001 >nul',
      'echo Début : %date% %time% > "$log"',
      ':attente',
      'tasklist /FI "PID eq $pid" 2>nul | find "$pid" >nul && '
          '(ping -n 2 127.0.0.1 >nul & goto attente)',
      'ping -n 2 127.0.0.1 >nul',
      'robocopy "${unpacked.path}" "$installDir" /E /R:10 /W:1 '
          '/NFL /NDL /NJH /NP >> "$log" 2>&1',
      'set RC=%ERRORLEVEL%',
      'echo robocopy : %RC% >> "$log"',
      // Réussi : le zip et les fichiers décompressés sont supprimés.
      'if %RC% GEQ 8 (echo ECHEC >> "$log") else (echo OK >> "$log" '
          '& del /q "${zip.path}" & rmdir /s /q "${unpacked.path}")',
      'start "" "$exe"',
      '',
    ].join('\r\n'));

    onProgress?.call(1, 'Redémarrage…');
    // « start » ouvre une console à part, indépendante de l'app : le script
    // continue après la fermeture de l'app.
    await Process.start(
      'cmd.exe',
      ['/c', 'start', 'AI Clip This - mise a jour', '/min', 'cmd.exe', '/c',
        script.path],
      mode: ProcessStartMode.detached,
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await ProjectStore.instance.flush();
    quickExit();
  }

  /// Refuse un fichier incomplet ou qui n'est pas celui annoncé.
  Future<void> _verify(File file, String? expected) async {
    if (expected == null) return;
    final digest = await sha256.bind(file.openRead()).first;
    if (digest.toString() != expected.toLowerCase()) {
      await file.delete();
      throw Exception(
          'Le fichier téléchargé est incomplet ou ne correspond pas à la '
          'version annoncée. Réessaie dans quelques minutes.');
    }
  }

  Future<Map<String, dynamic>?> _getJson(HttpClient client, String url) async {
    final request = await client.getUrl(Uri.parse(url));
    request.headers.set('Accept', 'application/vnd.github+json');
    final response = await request.close();
    if (response.statusCode != 200) {
      await response.drain<void>();
      return null;
    }
    final text = await response.transform(utf8.decoder).join();
    return jsonDecode(text) as Map<String, dynamic>;
  }

  Future<Directory> _workDir() async {
    final temp = await getTemporaryDirectory();
    return Directory('${temp.path}${Platform.pathSeparator}ai_clip_this_update')
      ..createSync(recursive: true);
  }

  /// Fichier de la version [update] : réutilisé s'il est déjà téléchargé
  /// et intact, repris là où il s'était arrêté s'il est incomplet, sinon
  /// téléchargé. Les fichiers des autres versions sont supprimés.
  Future<File> _obtain(
    AvailableUpdate update,
    String url,
    double share,
    void Function(double progress, String message)? onProgress,
  ) async {
    final work = await _workDir();
    final ext = Platform.isAndroid ? 'apk' : 'zip';
    final file = File('${work.path}${Platform.pathSeparator}v${update.build}.$ext');
    await _deleteOtherVersions(work, keep: update.build);

    final expectedSize = update.expectedSize;
    if (file.existsSync()) {
      final size = file.lengthSync();
      if (expectedSize != null && size == expectedSize) {
        onProgress?.call(share * 0.95, 'Fichier déjà téléchargé, vérification…');
        if (await _matches(file, update.expectedSha256)) return file;
        await file.delete(); // abîmé : on recommence
      } else if (expectedSize != null && size > expectedSize) {
        await file.delete();
      }
    }

    await _download(url, file, (p) {
      onProgress?.call(p * share, 'Téléchargement : ${(p * 100).round()} %');
    });
    onProgress?.call(share + 0.02, 'Vérification du fichier…');
    await _verify(file, update.expectedSha256);
    return file;
  }

  Future<bool> _matches(File file, String? expected) async {
    if (expected == null) return true;
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString() == expected.toLowerCase();
  }

  /// Garde seulement le fichier de la version [keep] (et le journal).
  Future<void> _deleteOtherVersions(Directory work, {int? keep}) async {
    for (final entry in work.listSync()) {
      final name = entry.path.split(Platform.pathSeparator).last;
      final match = RegExp(r'^v(\d+)\.(zip|apk)$').firstMatch(name);
      final old = match != null && int.parse(match.group(1)!) != keep;
      // Restes des anciennes versions de l'outil de mise à jour.
      final legacy = name == 'update.zip' ||
          name == 'install.ps1' ||
          name == 'new' ||
          name == 'ai_clip_this_update.apk';
      if (old || legacy) {
        try {
          await entry.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  @override
  Future<void> cleanup() async {
    try {
      final work = await _workDir();
      for (final entry in work.listSync()) {
        final name = entry.path.split(Platform.pathSeparator).last;
        final match = RegExp(r'^v(\d+)\.(zip|apk)$').firstMatch(name);
        // Version déjà installée (ou plus ancienne) : inutile.
        final installed =
            match != null && int.parse(match.group(1)!) <= buildNumber;
        final legacy = name == 'update.zip' ||
            name == 'install.ps1' ||
            name == 'new' ||
            name == 'ai_clip_this_update.apk';
        if (installed || legacy) {
          try {
            await entry.delete(recursive: true);
          } catch (_) {}
        }
      }
      // L'ancien emplacement de l'APK (avant la version 0.15).
      final temp = await getTemporaryDirectory();
      final oldApk = File('${temp.path}/ai_clip_this_update.apk');
      if (oldApk.existsSync()) await oldApk.delete();
    } catch (_) {}
  }

  /// Télécharge [url] dans [target]. Si [target] contient déjà le début du
  /// fichier, le téléchargement reprend à cet endroit.
  Future<void> _download(
    String url,
    File target,
    void Function(double progress) onProgress,
  ) async {
    final client = HttpClient()..userAgent = 'AI-Clip-This';
    try {
      final already = target.existsSync() ? target.lengthSync() : 0;
      final request = await client.getUrl(Uri.parse(url));
      if (already > 0) request.headers.set('Range', 'bytes=$already-');
      final response = await request.close();

      final resumed = response.statusCode == 206;
      if (response.statusCode != 200 && !resumed) {
        await response.drain<void>();
        throw Exception('Téléchargement refusé (${response.statusCode}).');
      }
      final offset = resumed ? already : 0;
      final total = response.contentLength < 0
          ? -1
          : response.contentLength + offset;
      var received = offset;
      final sink = target.openWrite(
          mode: resumed ? FileMode.append : FileMode.write);
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) onProgress(received / total);
        }
      } finally {
        await sink.close();
      }
    } finally {
      client.close();
    }
  }
}
