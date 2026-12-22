import 'dart:convert';
import 'dart:io';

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
      : 'Télécharger la nouvelle version';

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
      final assets = <String, String>{
        for (final a in (release['assets'] as List? ?? const []))
          (a['name'] as String): (a['browser_download_url'] as String),
      };
      final versionUrl = assets['version.json'];
      if (versionUrl == null) {
        return const UpdateUnavailable('Aucune version publiée pour l’instant.');
      }
      final version = await _getJson(client, versionUrl);
      final build = (version?['build'] as num?)?.toInt() ?? 0;
      if (build <= buildNumber) return const UpToDate();
      return UpdateAvailable(AvailableUpdate(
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
      // Android : le navigateur télécharge l'APK, Android propose ensuite
      // de l'installer.
      final url = update.androidApk ?? update.pageUrl;
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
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
      onProgress?.call(p * 0.9, 'Téléchargement : ${(p * 100).round()} %');
    });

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

    // 3. Un petit script attend la fermeture de l'app, remplace ses
    //    fichiers, puis la relance.
    // Apostrophes doublées : chemins sûrs dans le script PowerShell.
    String q(String path) => path.replaceAll("'", "''");
    final exe = q(Platform.resolvedExecutable);
    final installDir = q(File(Platform.resolvedExecutable).parent.path);
    final script = File('${work.path}\\install.ps1');
    script.writeAsStringSync('''
\$ErrorActionPreference = 'Stop'
Wait-Process -Id $pid -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 500
Copy-Item -Path '${q(unpacked.path)}\\*' -Destination '$installDir' -Recurse -Force
Start-Process -FilePath '$exe'
Remove-Item -LiteralPath '${q(zip.path)}' -Force -ErrorAction SilentlyContinue
''');
    onProgress?.call(1, 'Redémarrage…');
    await Process.start(
      'powershell',
      ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
        '-File', script.path],
      mode: ProcessStartMode.detached,
    );
    exit(0);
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
