import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:kupon_office_admin/app/theme/app_theme.dart';
import 'package:kupon_office_admin/app/widgets/admin_entrance.dart';
import 'package:kupon_office_admin/app/widgets/kupon_loader.dart';
import 'package:kupon_office_admin/core/widgets/app_snackbar.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Revisão de verificações de identidade (BI + selfie) de passageiros e
/// motoristas. As imagens estão no bucket privado `identity-documents` e são
/// mostradas por URLs assinadas de curta duração.
class AdminIdentityVerificationsPage extends StatefulWidget {
  const AdminIdentityVerificationsPage({super.key});

  @override
  State<AdminIdentityVerificationsPage> createState() =>
      _AdminIdentityVerificationsPageState();
}

class _AdminIdentityVerificationsPageState
    extends State<AdminIdentityVerificationsPage> {
  final _db = Supabase.instance.client;

  bool _loading = true;
  bool _loadFailed = false;
  bool _required = true;
  bool _savingRequirement = false;
  String? _busyId;
  String _filter = 'pending';
  int _limit = 300;
  List<Map<String, dynamic>> _rows = [];

  final Map<String, Future<String?>> _urlFutures = {};

  static const _bucket = 'identity-documents';

  static const _filters = [
    ('pending', 'Pendentes'),
    ('approved', 'Aprovadas'),
    ('rejected', 'Recusadas'),
    ('all', 'Todas'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final setting = await _db
          .from('kupon_settings')
          .select('value')
          .eq('key', 'identity_verification_required')
          .maybeSingle();
      final requiredValue = setting?['value'];
      final required = requiredValue == true ||
          requiredValue == 'true' ||
          requiredValue?.toString() == 'true';

      final data = await _db
          .from('identity_verifications')
          .select()
          .order('created_at', ascending: false)
          .limit(_limit);

      final rows = data
          .map<Map<String, dynamic>>((r) => Map<String, dynamic>.from(r))
          .toList();

      final ids = rows
          .map((r) => r['user_id'])
          .whereType<String>()
          .toSet()
          .toList();
      final usersById = <String, Map<String, dynamic>>{};
      if (ids.isNotEmpty) {
        final users = await _db
            .from('users')
            .select('id, name, email, phone, role, photo_url')
            .inFilter('id', ids);
        for (final u in users) {
          final map = Map<String, dynamic>.from(u);
          usersById[map['id'] as String] = map;
        }
      }
      for (final row in rows) {
        row['_user'] = usersById[row['user_id']];
      }

      if (!mounted) return;
      setState(() {
        _rows = rows;
        _required = required;
        _loading = false;
        _loadFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  List<Map<String, dynamic>> get _filtered {
    if (_filter == 'all') return _rows;
    return _rows.where((r) => r['status'] == _filter).toList();
  }

  int _count(String status) => _rows.where((r) => r['status'] == status).length;

  Future<String?> _signedUrl(String path) {
    return _urlFutures.putIfAbsent(path, () async {
      try {
        return await _db.storage.from(_bucket).createSignedUrl(path, 600);
      } catch (_) {
        return null;
      }
    });
  }

  Future<void> _review(Map<String, dynamic> row, String status) async {
    final isApprove = status == 'approved';
    final note = await _askNote(isApprove: isApprove);
    if (note == null) return;

    setState(() => _busyId = row['id'] as String);
    try {
      await _db.rpc(
        'review_identity_verification',
        params: {
          'p_verification_id': row['id'],
          'p_status': status,
          'p_note': note.isEmpty ? null : note,
        },
      );
      if (!mounted) return;
      _toast(
        isApprove
            ? 'Verificação aprovada com sucesso.'
            : 'Verificação recusada com sucesso.',
      );
      setState(() => _busyId = null);
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyId = null);
      _toast('Erro ao rever: $e', error: true);
    }
  }

  Future<void> _setRequired(bool value) async {
    if (_savingRequirement) return;
    setState(() => _savingRequirement = true);
    try {
      await _db.rpc(
        'admin_set_identity_verification_required',
        params: {'p_required': value},
      );
      if (!mounted) return;
      setState(() {
        _required = value;
        _savingRequirement = false;
      });
      _toast(
        value
            ? 'Bloqueio ativado: só utilizadores verificados podem operar.'
            : 'Bloqueio desativado: verificação fica opcional.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingRequirement = false);
      _toast('Erro ao atualizar a configuração: $e', error: true);
    }
  }

  Future<String?> _askNote({required bool isApprove}) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceContainerHigh,
        title: Text(
          isApprove ? 'Aprovar verificação' : 'Recusar verificação',
          style: GoogleFonts.spaceGrotesk(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: const Color(0xFFE5E2E1),
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isApprove
                  ? 'Marca o perfil como verificado. O utilizador recebe uma notificação com a decisão.'
                  : 'O utilizador vê a nota e pode enviar novos documentos. A nota é obrigatória.',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 13,
                color: const Color(0xFFE2BFB0),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLines: 3,
              autofocus: true,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 13,
                color: const Color(0xFFE5E2E1),
              ),
              decoration: InputDecoration(
                hintText: isApprove
                    ? 'Nota da decisão (opcional)'
                    : 'Motivo da recusa (obrigatório)',
                hintStyle: const TextStyle(color: Color(0xFFE2BFB0)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryContainer,
              foregroundColor: const Color(0xFF050505),
            ),
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(
              isApprove ? 'Aprovar' : 'Recusar',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (result == null) return null;
    if (!isApprove && result.isEmpty) {
      _toast('Indica o motivo da recusa.', error: true);
      return null;
    }
    return result;
  }

  Future<void> _openImages(
    List<(String label, String? path)> images, {
    required String title,
  }) async {
    final valid = images
        .where((e) => e.$2 != null && e.$2!.isNotEmpty)
        .toList();
    if (valid.isEmpty) {
      _toast('Esta verificação não tem imagens associadas.', error: true);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.surfaceContainerHigh,
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760, maxHeight: 820),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFFE5E2E1),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        for (final item in valid) ...[
                          _dialogImage(item.$1, item.$2!),
                          const SizedBox(height: 12),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dialogImage(String label, String path) {
    return FutureBuilder<String?>(
      future: _signedUrl(path),
      builder: (context, snapshot) {
        final url = snapshot.data;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: const Color(0xFFE2BFB0),
              ),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: url == null
                  ? Container(
                      height: 180,
                      width: double.infinity,
                      color: AppTheme.surface,
                      alignment: Alignment.center,
                      child: snapshot.connectionState ==
                              ConnectionState.waiting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Não foi possível carregar a imagem.'),
                    )
                  : Image.network(
                      url,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => Container(
                        height: 180,
                        width: double.infinity,
                        color: AppTheme.surface,
                        alignment: Alignment.center,
                        child: const Text(
                          'Não foi possível carregar a imagem.',
                        ),
                      ),
                    ),
            ),
            if (url != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => launchUrl(
                    Uri.parse(url),
                    mode: LaunchMode.externalApplication,
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 15),
                  label: const Text('Abrir'),
                ),
              ),
          ],
        );
      },
    );
  }

  String _userName(Map<String, dynamic> row) {
    final user = row['_user'] as Map<String, dynamic>? ?? const {};
    return user['name'] as String? ?? 'Utilizador';
  }

  String _userContact(Map<String, dynamic> row) {
    final user = row['_user'] as Map<String, dynamic>? ?? const {};
    final parts = <String>[];
    final phone = user['phone'] as String?;
    final email = user['email'] as String?;
    if (phone != null && phone.isNotEmpty) parts.add(phone);
    if (email != null && email.isNotEmpty) parts.add(email);
    return parts.join(' · ');
  }

  String _userRole(Map<String, dynamic> row) {
    final user = row['_user'] as Map<String, dynamic>? ?? const {};
    final role = user['role'] as String? ?? 'passenger';
    switch (role) {
      case 'driver':
        return 'Motorista';
      case 'admin':
        return 'Admin';
      default:
        return 'Passageiro';
    }
  }

  String _fmtDate(Object? v) {
    final d = DateTime.tryParse(v?.toString() ?? '');
    if (d == null) return '—';
    final local = d.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  String _fmtDay(Object? v) {
    final d = DateTime.tryParse(v?.toString() ?? '');
    if (d == null) return '—';
    return '${d.day.toString().padLeft(2, '0')}/'
        '${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    showAdminSnackBar(
      context,
      message: msg,
      type: error ? AdminSnackType.error : AdminSnackType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: AppTheme.surface,
        body: Center(child: KuponLoader()),
      );
    }

    final rows = _filtered;
    final showMore = _rows.length >= _limit;
    final emptyText = _loadFailed ? 'Sem dados' : 'Nada neste filtro';

    final header = <Widget>[
      _buildHeader(),
      const SizedBox(height: 16),
      _buildRequirementCard(),
      const SizedBox(height: 16),
      if (_loadFailed) ...[_buildError(), const SizedBox(height: 16)],
      _buildKpis(),
      const SizedBox(height: 24),
      _buildFilters(),
      const SizedBox(height: 12),
    ];

    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: AdminEntrance(
        key: const ValueKey('admin_identity_verifications_entrance'),
        duration: const Duration(milliseconds: 320),
        offsetY: 12,
        child: RefreshIndicator(
          onRefresh: _load,
          color: AppTheme.primaryContainer,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(
              MediaQuery.sizeOf(context).width < 600 ? 16 : 24,
            ),
            itemCount: header.length + (rows.isEmpty ? 1 : rows.length) +
                (showMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index < header.length) return header[index];
              final i = index - header.length;
              if (rows.isEmpty) {
                return Column(
                  children: [_buildEmpty(emptyText), const SizedBox(height: 32)],
                );
              }
              if (i < rows.length) return _buildCard(rows[i]);
              return Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 32),
                child: Center(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      _limit += 300;
                      _load();
                    },
                    icon: const Icon(Icons.expand_more_rounded, size: 18),
                    label: const Text('Carregar mais'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppTheme.primaryContainer.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppTheme.primaryContainer.withValues(alpha: 0.3),
            ),
          ),
          child: const Icon(
            Icons.verified_user_rounded,
            color: AppTheme.primaryContainer,
            size: 22,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Verificações de identidade',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFFE5E2E1),
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'BI e selfie de passageiros e motoristas · documentos privados',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 12,
                  color: const Color(0xFFE2BFB0).withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Atualizar dados',
          onPressed: _load,
          icon: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppTheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            child: const Icon(
              Icons.refresh_rounded,
              color: Color(0xFFE5E2E1),
              size: 18,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRequirementCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _required
              ? AppTheme.primaryContainer.withValues(alpha: 0.55)
              : AppTheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        children: [
          Icon(
            _required
                ? Icons.verified_user_rounded
                : Icons.verified_user_outlined,
            color: _required
                ? AppTheme.primaryContainer
                : const Color(0xFFE2BFB0),
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Exigir verificação de identidade',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFFE5E2E1),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _required
                      ? 'Ativo: passageiros e motoristas sem verificação aprovada não podem criar viagens/entregas, aceitar nem ficar online.'
                      : 'Inativo: a verificação é opcional e não bloqueia viagens, entregas nem o estado online.',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 11.5,
                    height: 1.35,
                    color: const Color(0xFFE2BFB0).withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (_savingRequirement)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Switch(
              value: _required,
              activeThumbColor: const Color(0xFF050505),
              activeTrackColor: AppTheme.primaryContainer,
              onChanged: _setRequired,
            ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.errorContainer.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppTheme.errorContainer.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFFCF6679)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Não foi possível carregar as verificações. Verifica a ligação e tenta novamente.',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 12.5,
                color: const Color(0xFFE2BFB0),
              ),
            ),
          ),
          TextButton(onPressed: _load, child: const Text('Tentar')),
        ],
      ),
    );
  }

  Widget _buildKpis() {
    Widget kpi(String label, String value, Color color) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: AppTheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: const Color(0xFFE2BFB0).withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = constraints.maxWidth < 560
            ? constraints.maxWidth
            : (constraints.maxWidth - 20) / 3;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            SizedBox(
              width: cardWidth,
              child: kpi(
                'Pendentes',
                _count('pending').toString(),
                const Color(0xFFFFB74D),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: kpi(
                'Aprovadas',
                _count('approved').toString(),
                const Color(0xFF4CAF88),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: kpi(
                'Recusadas',
                _count('rejected').toString(),
                const Color(0xFFCF6679),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFilters() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (value, label) in _filters)
          ChoiceChip(
            label: Text(label),
            selected: _filter == value,
            onSelected: (_) => setState(() => _filter = value),
            selectedColor: AppTheme.primaryContainer,
            labelStyle: GoogleFonts.spaceGrotesk(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _filter == value
                  ? const Color(0xFF050505)
                  : const Color(0xFFE2BFB0),
            ),
            backgroundColor: AppTheme.surfaceContainerLow,
          ),
      ],
    );
  }

  Widget _buildCard(Map<String, dynamic> row) {
    final status = row['status'] as String? ?? 'pending';
    final busy = _busyId == row['id'];
    final (statusLabel, statusColor) = switch (status) {
      'approved' => ('Aprovada', const Color(0xFF4CAF88)),
      'rejected' => ('Recusada', const Color(0xFFCF6679)),
      _ => ('Pendente', const Color(0xFFFFB74D)),
    };
    final role = _userRole(row);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppTheme.primaryContainer.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.badge_rounded,
                  color: AppTheme.primaryContainer,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            _userName(row),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFE5E2E1),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _chip(role, const Color(0xFF6EA8FE)),
                        const SizedBox(width: 6),
                        _chip(statusLabel, statusColor),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (_userContact(row).isNotEmpty)
                      Text(
                        _userContact(row),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 11,
                          color: const Color(0xFFE2BFB0).withValues(alpha: 0.75),
                        ),
                      ),
                    const SizedBox(height: 2),
                    Text(
                      'BI ${row['bi_number'] ?? '—'} · validade ${_fmtDay(row['bi_expiry'])}',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 11.5,
                        color: const Color(0xFFE2BFB0),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Nome no BI: ${row['full_name'] ?? '—'}',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 11.5,
                        color: const Color(0xFFE2BFB0).withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Enviado em ${_fmtDate(row['created_at'])}'
                      '${row['reviewed_at'] != null ? ' · revisto em ${_fmtDate(row['reviewed_at'])}' : ''}',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 11,
                        color: const Color(0xFFE2BFB0).withValues(alpha: 0.55),
                      ),
                    ),
                    if (row['review_note'] != null &&
                        (row['review_note'] as String).isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Nota: ${row['review_note']}',
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 11.5,
                          color: const Color(0xFFE2BFB0),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () => _openImages(
                  [
                    ('Frente do BI', row['bi_front_path'] as String?),
                    ('Verso do BI', row['bi_back_path'] as String?),
                  ],
                  title: 'BI de ${_userName(row)}',
                ),
                icon: const Icon(Icons.credit_card_rounded, size: 16),
                label: const Text('Ver BI'),
              ),
              OutlinedButton.icon(
                onPressed: () => _openImages(
                  [('Selfie', row['selfie_path'] as String?)],
                  title: 'Selfie de ${_userName(row)}',
                ),
                icon: const Icon(Icons.face_rounded, size: 16),
                label: const Text('Ver selfie'),
              ),
              if (busy)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else ...[
                TextButton.icon(
                  onPressed: () => _review(row, 'approved'),
                  icon: const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                  ),
                  label: const Text('Aprovar'),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF4CAF88),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _review(row, 'rejected'),
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: const Text('Recusar'),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFFFB74D),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: GoogleFonts.spaceGrotesk(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _buildEmpty(String text) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 24),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Center(
        child: Text(
          text,
          style: GoogleFonts.spaceGrotesk(
            fontSize: 13,
            color: const Color(0xFFE2BFB0).withValues(alpha: 0.6),
          ),
        ),
      ),
    );
  }
}
