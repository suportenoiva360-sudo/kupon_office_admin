import 'package:kupon_office_admin/app/widgets/kupon_loader.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:kupon_office_admin/app/theme/app_theme.dart';
import 'package:kupon_office_admin/core/widgets/app_snackbar.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:kupon_office_admin/app/widgets/admin_entrance.dart';
class AdminAppReleasesPage extends StatefulWidget {
  const AdminAppReleasesPage({super.key});

  @override
  State<AdminAppReleasesPage> createState() => _AdminAppReleasesPageState();
}

class _AdminAppReleasesPageState extends State<AdminAppReleasesPage> {
  final _db = Supabase.instance.client;
  final _latestVersion = TextEditingController();
  final _latestBuild = TextEditingController();
  final _minimumVersion = TextEditingController();
  final _minimumBuild = TextEditingController();
  final _apkUrl = TextEditingController();
  final _appStoreUrl = TextEditingController();
  String _platform = 'android';
  final _notes = TextEditingController();
  bool _forceUpdate = false;
  bool _active = false;
  bool _loading = true;
  bool _saving = false;
  DateTime? _updatedAt;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _latestVersion.dispose();
    _latestBuild.dispose();
    _minimumVersion.dispose();
    _minimumBuild.dispose();
    _apkUrl.dispose();
    _appStoreUrl.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    _latestVersion.clear();
    _latestBuild.clear();
    _minimumVersion.clear();
    _minimumBuild.clear();
    _apkUrl.clear();
    _appStoreUrl.clear();
    _notes.clear();
    _forceUpdate = false;
    _active = false;
    _updatedAt = null;
    try {
      final row = await _db
          .from('app_releases')
          .select()
          .eq('platform', _platform)
          .maybeSingle();
      if (row != null) {
        _latestVersion.text = '${row['latest_version'] ?? '1.0.0'}';
        _latestBuild.text = '${row['latest_build'] ?? 1}';
        _minimumVersion.text = '${row['minimum_version'] ?? '1.0.0'}';
        _minimumBuild.text = '${row['minimum_build'] ?? 1}';
        _apkUrl.text = '${row['apk_url'] ?? ''}';
        _appStoreUrl.text = '${row['app_store_url'] ?? ''}';
        _notes.text = '${row['release_notes'] ?? ''}';
        _forceUpdate = row['force_update'] == true;
        _active = row['is_active'] != false;
        _updatedAt = DateTime.tryParse('${row['updated_at']}')?.toLocal();
      }
    } catch (error) {
      if (mounted) {
        showAdminSnackBar(
          context,
          message:
              'Não foi possível carregar as versões. Confirme se a migração app_releases foi aplicada.',
          type: AdminSnackType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _validVersion(String value) =>
      RegExp(r'^\d+\.\d+\.\d+$').hasMatch(value.trim());

  int _compareVersions(String left, String right) {
    final a = left.split('.').map((part) => int.parse(part)).toList();
    final b = right.split('.').map((part) => int.parse(part)).toList();
    for (var i = 0; i < 3; i++) {
      final comparison = a[i].compareTo(b[i]);
      if (comparison != 0) return comparison;
    }
    return 0;
  }

  Future<void> _save() async {
    final latest = _latestVersion.text.trim();
    final minimum = _minimumVersion.text.trim();
    final latestBuild = int.tryParse(_latestBuild.text.trim());
    final minimumBuild = int.tryParse(_minimumBuild.text.trim());
    final apk = _apkUrl.text.trim();
    final storeUrl = _appStoreUrl.text.trim();
    final distributionUrl = _platform == 'ios' ? storeUrl : apk;
    if (!_validVersion(latest) ||
        !_validVersion(minimum) ||
        latestBuild == null ||
        minimumBuild == null ||
        latestBuild < 1 ||
        minimumBuild < 1 ||
        minimumBuild > latestBuild ||
        (_validVersion(latest) &&
            _validVersion(minimum) &&
            _compareVersions(minimum, latest) > 0)) {
      showAdminSnackBar(
        context,
        message: 'Verifique as versões e os números de compilação.',
        type: AdminSnackType.error,
      );
      return;
    }
    if (_active &&
        (latest != '1.0.0' || latestBuild > 1) &&
        distributionUrl.isEmpty) {
      showAdminSnackBar(
        context,
        message: _platform == 'ios'
            ? 'Adicione o endereço HTTPS da App Store antes de publicar uma nova versão.'
            : 'Adicione o link HTTPS do APK antes de publicar uma nova versão.',
        type: AdminSnackType.error,
      );
      return;
    }
    if (distributionUrl.isNotEmpty) {
      final uri = Uri.tryParse(distributionUrl);
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
        showAdminSnackBar(
          context,
          message: 'O endereço de actualização deve começar por https://.',
          type: AdminSnackType.error,
        );
        return;
      }
    }
    setState(() => _saving = true);
    try {
      await _db.from('app_releases').upsert({
        'platform': _platform,
        'latest_version': latest,
        'latest_build': latestBuild,
        'minimum_version': minimum,
        'minimum_build': minimumBuild,
        'apk_url': _platform == 'android' ? apk : '',
        'app_store_url': _platform == 'ios' ? storeUrl : '',
        'release_notes': _notes.text.trim(),
        'force_update': _forceUpdate,
        'is_active': _active,
        'updated_by': _db.auth.currentUser?.id,
      }, onConflict: 'platform');
      if (mounted) {
        showAdminSnackBar(
          context,
          message:
              'Configuração ${_platform.toUpperCase()} guardada com sucesso.',
          type: AdminSnackType.success,
        );
      }
      await _load();
    } catch (error) {
      if (mounted) {
        showAdminSnackBar(
          context,
          message:
              'Falha ao guardar. Confirme a migração e as permissões de administrador.',
          type: AdminSnackType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: AdminEntrance(
        key: ValueKey('admin_app_releases_page_entrance'),
        duration: const Duration(milliseconds: 320),
        offsetY: 12,
        child: _loading
          ? const Center(child: KuponLoader())
          : ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  'VERSÕES E ACTUALIZAÇÕES',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                    color: AppTheme.primaryContainer,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _platform,
                  dropdownColor: AppTheme.surface,
                  decoration: const InputDecoration(
                    labelText: 'Plataforma',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'android', child: Text('Android')),
                    DropdownMenuItem(value: 'ios', child: Text('iOS')),
                  ],
                  onChanged: (value) {
                    if (value == null || value == _platform) return;
                    setState(() => _platform = value);
                    _load();
                  },
                ),
                const SizedBox(height: 20),
                Text(
                  'Distribuição ${_platform == 'ios' ? 'iOS' : 'Android'}',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _platform == 'ios'
                      ? 'Configure a versão iOS, a versão mínima e o endereço da App Store. A publicação pode ser feita mais tarde.'
                      : 'Publique uma versão APK, defina a versão mínima aceite e controle quando a actualização passa a ser obrigatória.',
                  style: TextStyle(
                    color: AppTheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                if (_updatedAt != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Última alteração: ${_updatedAt!.toString().substring(0, 16)}',
                    style: TextStyle(
                      color: AppTheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                _section('VERSÃO DISPONÍVEL', Icons.new_releases_outlined, [
                  _field(_latestVersion, 'Versão mais recente', hint: '1.0.1'),
                  _field(
                    _latestBuild,
                    'Build mais recente',
                    hint: '2',
                    numeric: true,
                  ),
                  if (_platform == 'android')
                    _field(
                      _apkUrl,
                      'Link directo do APK',
                      hint: 'https://.../kupon.apk',
                    )
                  else
                    _field(
                      _appStoreUrl,
                      'Endereço da aplicação na App Store',
                      hint: 'https://apps.apple.com/app/id...',
                    ),
                  _field(
                    _notes,
                    'Novidades desta versão',
                    hint: 'Correcções e melhorias...',
                    maxLines: 4,
                  ),
                ]),
                const SizedBox(height: 16),
                _section('COMPATIBILIDADE', Icons.shield_outlined, [
                  _field(
                    _minimumVersion,
                    'Versão mínima suportada',
                    hint: '1.0.0',
                  ),
                  _field(
                    _minimumBuild,
                    'Build mínimo suportado',
                    hint: '1',
                    numeric: true,
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: AppTheme.primaryContainer,
                    title: const Text(
                      'Forçar actualização para todos os utilizadores desactualizados',
                    ),
                    subtitle: const Text(
                      'Quando activado, não será possível adiar a actualização.',
                    ),
                    value: _forceUpdate,
                    onChanged: (value) => setState(() => _forceUpdate = value),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: AppTheme.primaryContainer,
                    title: const Text('Publicação activa'),
                    subtitle: const Text(
                      'Desactive temporariamente a verificação de novas versões.',
                    ),
                    value: _active,
                    onChanged: (value) => setState(() => _active = value),
                  ),
                ]),
                const SizedBox(height: 20),
                SizedBox(
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.publish_rounded),
                    label: Text(
                      _saving ? 'A PUBLICAR...' : 'PUBLICAR CONFIGURAÇÃO',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Importante: o APK deve ser assinado com a mesma chave usada na versão instalada. O número build deve aumentar em cada publicação. O ficheiro APK deve estar num endereço HTTPS acessível aos utilizadores.',
                  style: TextStyle(
                    color: AppTheme.onSurfaceVariant,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ],
            ),
      ),
    );
  }

  Widget _section(String title, IconData icon, List<Widget> children) =>
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF2A2A2A)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppTheme.primaryContainer),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: GoogleFonts.spaceGrotesk(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            ...children,
          ],
        ),
      );

  Widget _field(
    TextEditingController controller,
    String label, {
    String? hint,
    bool numeric = false,
    int maxLines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextField(
      controller: controller,
      keyboardType: numeric
          ? TextInputType.number
          : (maxLines > 1 ? TextInputType.multiline : TextInputType.text),
      maxLines: maxLines,
      style: const TextStyle(color: AppTheme.onSurface),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: AppTheme.inputBackground,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}
