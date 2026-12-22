/// Dans le navigateur, whisper.cpp télécharge le modèle Silero depuis
/// l'app elle-même (même origine).
Future<String?> resolveVadModel(String asset) async =>
    Uri.base.resolve('assets/$asset').toString();
