import 'package:material_ui/material_ui.dart';

import '../services/gpu/gpu_policy.dart';
import '../services/transcription_service.dart';
import '../services/update/app_version.dart';
import '../services/update/update_service.dart';
import '../theme/app_colors.dart';
import 'update_dialog.dart';
import 'welcome_dialog.dart';
import '../widgets/blur_popup.dart';
import '../widgets/sky.dart';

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
  String? _installError;
  String? _lastProblem;
  GpuStatus _gpu = GpuStatus.unsupported;

  Future<void> _setGpu(bool enabled) async {
    await GpuPolicy.setEnabled(enabled);
    await LocalTranscriptionService.unload();
    final status = await GpuPolicy.status();
    if (mounted) setState(() => _gpu = status);
  }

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
    GpuPolicy.status().then((s) {
      if (mounted) setState(() => _gpu = s);
    });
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

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SkyHeader(child: SkyTitle('Paramètres')),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              skyGutter(context),
              18,
              skyGutter(context),
              22,
            ),
            children: [
              if (_updates.supported) ...[
                _card([
                  ListTile(
                    leading: const Icon(
                      Icons.system_update_alt,
                      color: AppColors.coralText,
                    ),
                    title: const Text('Mises à jour'),
                    subtitle: Text(
                      versionLabel,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: _updateBody(),
                  ),
                ]),
                const SizedBox(height: 14),
              ],
              if (_gpu != GpuStatus.unsupported) ...[
                _card([
                  SwitchListTile(
                    secondary: const Icon(
                      Icons.memory,
                      color: AppColors.coralText,
                    ),
                    title: const Text('Carte graphique pour la transcription'),
                    subtitle: Text(
                      switch (_gpu) {
                        GpuStatus.disabledAfterCrash =>
                          'Coupée automatiquement après un plantage. '
                              'Tu peux la réessayer.',
                        GpuStatus.disabledByUser => 'Désactivée : la transcription utilise le processeur.',
                        _ =>
                          'Plus rapide. Repasse seule sur le processeur si '
                              'ton téléphone la gère mal.',
                      },
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                    value: _gpu == GpuStatus.enabled,
                    onChanged: _setGpu,
                  ),
                ]),
                const SizedBox(height: 14),
              ],
              _card([
                Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    leading: const Icon(
                      Icons.redeem,
                      color: AppColors.coralText,
                    ),
                    title: const Text('Code d’échange'),
                    subtitle: const Text(
                      'Utiliser un code reçu.',
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: AppColors.faint,
                    ),
                    onTap: _redeemCode,
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              _card([
                Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    leading: const Icon(
                      Icons.help_outline,
                      color: AppColors.coralText,
                    ),
                    title: const Text('À quoi sert l’app ?'),
                    subtitle: const Text(
                      'Revoir la présentation du premier lancement.',
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: AppColors.faint,
                    ),
                    onTap: () => showWelcomeDialog(context),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              _card(const [
                ListTile(
                  leading: Icon(
                    Icons.phone_android,
                    color: AppColors.coralText,
                  ),
                  title: Text('Traitement sur l’appareil'),
                  subtitle: Text(
                    'Tes vidéos ne quittent pas ton appareil.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  /// Saisie d'un code d'échange. Aucun code n'existe encore : la
  /// vérification sera branchée ici quand ils seront mis en place.
  Future<void> _redeemCode() async {
    final controller = TextEditingController();
    final code = await showBlurDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Code d’échange'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'Entre ton code'),
          onSubmitted: (v) => Navigator.of(context).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || code == null || code.trim().isEmpty) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Ce code n’est pas valide.')));
  }

  Widget _updateBody() {
    final result = _result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_lastProblem != null) ...[
          const Text(
            'La dernière mise à jour n’a pas pu remplacer les fichiers. '
            'Ferme les autres fenêtres d’AI Clip This et réessaie.',
            style: TextStyle(color: AppColors.warning, fontSize: 13),
          ),
          const SizedBox(height: 8),
        ],
        if (result is UpToDate)
          const Text(
            'Tu as la dernière version.',
            style: TextStyle(color: AppColors.success, fontSize: 13),
          ),
        if (result is UpdateUnavailable)
          Text(
            result.reason,
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        if (result is UpdateAvailable) ...[
          Text(
            'Nouvelle version disponible : ${versionName(result.update.build)}',
            style: const TextStyle(
              color: AppColors.blueText,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => installUpdateWithDialog(context, result.update),
              icon: const Icon(Icons.download),
              label: Text(_updates.installLabel),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ],
        if (_installError != null) ...[
          const SizedBox(height: 8),
          Text(
            'Erreur : $_installError',
            style: const TextStyle(color: AppColors.error, fontSize: 12),
          ),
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
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              label: const Text('Vérifier les mises à jour'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _card(List<Widget> children) =>
      SkyCard(child: Column(children: children));
}
