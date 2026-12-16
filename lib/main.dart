
import 'package:flutter/material.dart';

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

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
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
                        onPressed: () => _message(context),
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
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('MES PROJETS',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1)),
                    SizedBox(height: 12),
                    Text(
                      'Aucune vidéo pour le moment.',
                      style: TextStyle(color: Colors.white54),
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
