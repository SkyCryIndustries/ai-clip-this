/// Navigateur : rien de spécial (la page doit rester ouverte).
class BackgroundWork {
  static Future<void> setup() async {}
  static int get active => 0;
  static Future<void> begin(String title) async {}
  static Future<void> update(String title, String text) async {}
  static Future<void> end(String doneMessage) async {}
}
