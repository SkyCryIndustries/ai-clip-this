/// Navigateur : rien n'est gardé, la présentation s'ouvre depuis les
/// Paramètres.
class WelcomeFlag {
  static Future<bool> seen() async => true;
  static Future<void> markSeen() async {}
}
