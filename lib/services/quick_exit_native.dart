import 'dart:ffi';
import 'dart:io';

/// Ferme l'app d'un coup. À appeler seulement une fois tout sauvegardé.
///
/// Une fermeture normale arrête un par un le lecteur vidéo, FFmpeg et le
/// moteur d'affichage, ce qui peut prendre plusieurs secondes sans rien
/// apporter : Windows récupère toute la mémoire à la fin du programme.
void quickExit() {
  if (Platform.isWindows) {
    try {
      final kernel32 = DynamicLibrary.open('kernel32.dll');
      final current = kernel32
          .lookupFunction<IntPtr Function(), int Function()>('GetCurrentProcess');
      final terminate = kernel32.lookupFunction<
          Int32 Function(IntPtr, Uint32),
          int Function(int, int)>('TerminateProcess');
      terminate(current(), 0);
    } catch (_) {
      // Repli : fermeture classique ci-dessous.
    }
  }
  exit(0);
}
