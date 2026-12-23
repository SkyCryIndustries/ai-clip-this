import 'package:material_ui/material_ui.dart';

import '../services/update/app_version.dart';
import '../services/update/update_service.dart';
import '../theme/app_colors.dart';

/// Onglet « Paramètres » : version de l'app et mises à jour.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final UpdateService _updates = UpdateService();

  bool _checking = false;
  UpdateCheck? _result;
  double? _installProgress;
  String? _installMessage;
  String? _installError;
  String? _lastProblem;

  void _onPending() {
    final update = pendingUpdate.value;
    if (update != null && mounted) {
      setState(() => _result = UpdateAvailable(update));
    }
  }

  @override
  void dispose() {
    pendingUpdate.removeListener(_onPending);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    pendingUpdate.addListener(_onPending);
    _onPending();
    _updates.lastUpdateProblem().then((p) {
      if (mounted && p != null) setState(() => _lastProblem = p);
    });
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _result = null;
      _installError = null;
    });
    final result = await _updates.check();
    if (!mounted) return;
    setState(() {
      _result = result;
      _checking = false;
    });
  }

  Future<void> _install(AvailableUpdate update) async {
    setState(() {
      _installProgress = 0;
      _installMessage = 'Préparation…';
      _installError = null;
    });
    try {
      await _updates.install(update, onProgress: (p, message) {
        if (mounted) {
          setState(() {
            _installProgress = p;
            _installMessage = message;
          });
        }
      });
      if (mounted) setState(() => _installProgress = null);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _installProgress = null;
        _installError = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(22, 30, 22, 22),
        children: [
          const Text(
            'Paramètres',
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 18),
          if (_updates.supported) ...[
            _card([
              ListTile(
                leading: const Icon(Icons.system_update_alt,
                    color: AppColors.accent),
                title: const Text('Mises à jour'),
                subtitle: Text(versionLabel,
                    style:
                        const TextStyle(color: Colors.white54, fontSize: 12)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: _updateBody(),
              ),
            ]),
            const SizedBox(height: 14),
          ],
          _card(const [
            ListTile(
              leading: Icon(Icons.phone_android, color: AppColors.accent),
              title: Text('Traitement sur l’appareil'),
              subtitle: Text(
                'Tes vidéos ne quittent pas ton appareil.',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _updateBody() {
    if (_installProgress != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_installMessage ?? '',
              style: const TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: _installProgress,
            color: AppColors.accent,
            backgroundColor: Colors.white10,
          ),
        ],
      );
    }

    final result = _result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_lastProblem != null) ...[
          const Text(
            'La dernière mise à jour n’a pas pu remplacer les fichiers. '
            'Ferme les autres fenêtres d’AI Clip This et réessaie.',
            style: TextStyle(color: Colors.orangeAccent, fontSize: 13),
          ),
          const SizedBox(height: 8),
        ],
        if (result is UpToDate)
          const Text('Tu as la dernière version.',
              style: TextStyle(color: Colors.greenAccent, fontSize: 13)),
        if (result is UpdateUnavailable)
          Text(result.reason,
              style: const TextStyle(color: Colors.white54, fontSize: 13)),
        if (result is UpdateAvailable) ...[
          Text('Nouvelle version disponible : ${result.update.build}',
              style: const TextStyle(
                  color: AppColors.accentLight, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _install(result.update),
              icon: const Icon(Icons.download),
              label: Text(_updates.installLabel),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.button,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ],
        if (_installError != null) ...[
          const SizedBox(height: 8),
          Text('Erreur : $_installError',
              style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
        ],
        if (result is! UpdateAvailable) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _checking ? null : _check,
              icon: _checking
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh),
              label: const Text('Vérifier les mises à jour'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _card(List<Widget> children) => Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(children: children),
      );
}
