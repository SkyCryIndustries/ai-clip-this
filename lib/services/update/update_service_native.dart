import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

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
      final temp = await getTemporaryDirectory();
      final apk = File('${temp.path}/ai_clip_this_update.apk');
      await _download(url, apk, (p) {
        onProgress?.call(p * 0.9, 'Téléchargement : ${(p * 100).round()} %');
      });
      onProgress?.call(0.93, 'Vérification du fichier…');
      await _verify(apk, update.expectedSha256);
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

    // 1. Téléchargement.
    final temp = await getTemporaryDirectory();
    final work = Directory('${temp.path}\\ai_clip_this_update')
      ..createSync(recursive: true);
    final zip = File('${work.path}\\update.zip');
    await _download(update.windowsZip!, zip, (p) {
      onProgress?.call(p * 0.85, 'Téléchargement : ${(p * 100).round()} %');
    });
    onProgress?.call(0.88, 'Vérification du fichier…');
    await _verify(zip, update.expectedSha256);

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
      'if %RC% GEQ 8 (echo ECHEC >> "$log") else (echo OK >> "$log" '
          '& del /q "${zip.path}")',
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
    exit(0);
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

  Future<void> _download(
    String url,
    File target,
    void Function(double progress) onProgress,
  ) async {
    final client = HttpClient()..userAgent = 'AI-Clip-This';
    try {
      final response = await (await client.getUrl(Uri.parse(url))).close();
      if (response.statusCode != 200) {
        throw Exception('Téléchargement refusé (${response.statusCode}).');
      }
      final total = response.contentLength;
      var received = 0;
      final sink = target.openWrite();
      await for (final chunk in response) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress(received / total);
      }
      await sink.close();
    } finally {
      client.close();
    }
  }
}
