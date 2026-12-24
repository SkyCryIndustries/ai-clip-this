/// Version de cette copie de l'app, inscrite au moment de la compilation
/// par GitHub (`--dart-define=BUILD_NUMBER=…`). 0 = compilée à la main.
const int buildNumber = int.fromEnvironment('BUILD_NUMBER');
const String buildCommit = String.fromEnvironment('BUILD_SHA');

/// Où l'app cherche ses mises à jour : un dépôt GitHub **public** dont la
/// release `dev-build` contient `version.json` et les fichiers de l'app.
const String updateRepo = String.fromEnvironment(
  'UPDATE_REPO',
  defaultValue: 'SkyCryIndustries/ai-clip-this',
);

const String updateTag = 'dev-build';

/// Nom affiché d'une version : 0.1, 0.2… 0.10, 0.11 (le numéro de
/// compilation après « 0. »).
String versionName(int build) => '0.$build';

String get versionLabel => buildNumber == 0
    ? 'Version de développement'
    : 'Version ${versionName(buildNumber)}'
        '${buildCommit.length >= 7 ? ' (${buildCommit.substring(0, 7)})' : ''}';
