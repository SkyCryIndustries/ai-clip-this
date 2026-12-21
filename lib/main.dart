
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:video_player/video_player.dart';
import 'dart:typed_data';
import 'services/transcription_service.dart';

void main() {
  runApp(const ClipThisApp());
}

class ClipThisApp extends StatelessWidget {
  const ClipThisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AI Clip This',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF10101B),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF9B6DFF),
        ),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
    const HomePage({super.key});

      @override
        State<HomePage> createState() => _HomePageState();
        }

        class _HomePageState extends State<HomePage> {
            String? _videoName;
              PlatformFile? _selectedVideo;
              bool _projectExpanded = false;   
  VideoPlayerController? _videoController;
  Uint8List? _videoBytes;
  bool _isAnalyzing = false;
List<String> _transcription = [];
String? _analysisError;

  @override
void dispose() {
  _videoController?.dispose();
  super.dispose();
}
Future<void> _analyzeVideo() async {
  if (_videoBytes == null || _videoName == null) {
    return;
  }

  setState(() {
    _isAnalyzing = true;
    _transcription = [];
    _analysisError = null;
  });

  try {
    final segments = await LocalTranscriptionService().transcribe(
      videoBytes: _videoBytes!,
      videoName: _videoName!,
      language: 'auto',
    );

    if (!mounted) return;

    setState(() {
      _transcription = segments.map((segment) => segment.text).toList();
      _isAnalyzing = false;
    });
  } catch (error) {
    if (!mounted) return;

    setState(() {
      _analysisError = error.toString();
      _isAnalyzing = false;
    });
  }
}
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 15),
              const Row(
                children: [
                  Icon(Icons.auto_awesome,
                      color: Color(0xFFB18AFF), size: 32),
                  SizedBox(width: 10),
                  Text(
                    'AI CLIP THIS',
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 35),
              const Text(
                'Transforme tes vidéos.',
                style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Laisse notre IA trouver les meilleurs moments.',
                style: TextStyle(color: Colors.white60, fontSize: 14),
              ),
              const SizedBox(height: 30),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(25),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF38245F), Color(0xFF19172C)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.video_library_outlined,
                        size: 55, color: Color(0xFFC6A7FF)),
                    const SizedBox(height: 18),
                    const Text(
                      'Prêt à créer ?',
                      style: TextStyle(
                          fontSize: 21, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 9),
                    const Text(
                      'Importe une vidéo pour commencer ton montage.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(                       
onPressed: () async {
  final PlatformFile? file = await FilePicker.pickFile(
    type: FileType.video,
  );

if (file != null) {
  final bytes = await file.readAsBytes();

  final controller = VideoPlayerController.networkUrl(
    Uri.dataFromBytes(
      bytes,
      mimeType: 'video/mp4',
    ),
  );

  await controller.initialize();

  await _videoController?.dispose();

  if (!mounted) {
    await controller.dispose();
    return;
  }

  setState(() {
    _selectedVideo = file;
    _videoName = file.name;
    _videoBytes = bytes;
    _videoController = controller;
  });
  }
},

                        icon: const Icon(Icons.add),
                        label: const Text('Importer une vidéo'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF9868F5),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 30),
              const Text(
                'Ton espace de création',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 15),
              _feature(
                Icons.auto_awesome,
                'Analyse intelligente',
                'Détection automatique des moments intéressants',
              ),
              _feature(
                Icons.content_cut,
                'Sélection des clips',
                'Choisis les meilleurs extraits proposés par l’IA',
              ),
              _feature(
                Icons.movie_creation_outlined,
                'Montage automatique',
                'Prépare une vidéo verticale prête à exporter',
              ),
              const SizedBox(height: 25),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B1A29),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('MES PROJETS',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1)),
                    SizedBox(height: 12),
                    InkWell(
  onTap: () {
    setState(() {
      _projectExpanded = !_projectExpanded;
    });
  },
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Icon(
            Icons.video_file,
            color: Color(0xFFB18AFF),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _videoName ?? 'Aucune vidéo pour le moment',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 16,
              ),
            ),
          ),
          Icon(
            _projectExpanded
                ? Icons.keyboard_arrow_up
                : Icons.keyboard_arrow_down,
            color: Colors.white70,
          ),
        ],
      ),
      if (_projectExpanded) ...[
        const SizedBox(height: 15),
        const Divider(color: Colors.white24),
        
const Text(
  'Vidéo importée',
  style: TextStyle(color: Colors.white70),
),
const SizedBox(height: 8),

if (_videoController != null &&
    _videoController!.value.isInitialized) ...[
  AspectRatio(
    aspectRatio: _videoController!.value.aspectRatio,
    child: VideoPlayer(_videoController!),
  ),
  Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      IconButton(
        onPressed: () async {
          final controller = _videoController!;
          if (controller.value.isPlaying) {
            await controller.pause();
          } else {
            await controller.play();
          }
          if (mounted) setState(() {});
        },
        icon: Icon(
          _videoController!.value.isPlaying
              ? Icons.pause
              : Icons.play_arrow,
          color: Colors.white,
          size: 32,
        ),
      ),
    ],
  ),
  VideoProgressIndicator(
    _videoController!,
    allowScrubbing: true,
    colors: VideoProgressColors(
      playedColor: Color(0xFF9868F5),
      bufferedColor: Colors.white30,
      backgroundColor: Colors.white12,
    ),
  ),
],
const SizedBox(height: 8),
const SizedBox(height: 20),

SizedBox(
  width: double.infinity,
  child: ElevatedButton.icon(
    onPressed: _isAnalyzing || _videoBytes == null
        ? null
        : _analyzeVideo,
    icon: _isAnalyzing
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
            ),
          )
        : const Icon(Icons.auto_awesome),
    label: Text(
      _isAnalyzing
          ? 'Analyse en cours...'
          : 'Analyser ma vidéo',
    ),
    style: ElevatedButton.styleFrom(
      backgroundColor: const Color(0xFF9868F5),
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 15),
    ),
  ),
),

if (_analysisError != null) ...[
  const SizedBox(height: 12),
  Text(
    'Erreur : $_analysisError',
    style: const TextStyle(color: Colors.redAccent),
  ),
],

if (_transcription.isNotEmpty) ...[
  const SizedBox(height: 20),
  const Text(
    'TRANSCRIPTION',
    style: TextStyle(
      fontWeight: FontWeight.bold,
      color: Color(0xFFB18AFF),
    ),
  ),
  const SizedBox(height: 10),
  ..._transcription.map(
    (text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(color: Colors.white70),
      ),
    ),
  ),
],
      ],
    ],
  ),
),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: const Color(0xFF191827),
        selectedItemColor: const Color(0xFFB18AFF),
        unselectedItemColor: Colors.white54,
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined), label: 'Accueil'),
          BottomNavigationBarItem(
              icon: Icon(Icons.video_library_outlined), label: 'Projets'),
          BottomNavigationBarItem(
              icon: Icon(Icons.settings_outlined), label: 'Paramètres'),
        ],
      ),
    );
  }

  static Widget _feature(IconData icon, String title, String description) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF1B1A29),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFFB18AFF), size: 29),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  Text(description,
                      style: const TextStyle(
                          color: Colors.white60, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static void _message(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('L’importation vidéo sera activée dans une prochaine étape.'),
      ),
    );
  }
}
