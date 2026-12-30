import 'dart:convert';
import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:kupon_office_admin/app/theme/app_theme.dart';
import 'package:kupon_office_admin/app/widgets/kupon_loader.dart';
import 'package:kupon_office_admin/core/widgets/app_snackbar.dart';

import 'package:kupon_office_admin/app/widgets/admin_entrance.dart';
import 'package:kupon_office_admin/core/auth/admin_access.dart';

class AdminEmployeesPage extends StatefulWidget {
  const AdminEmployeesPage({super.key});
  @override
  State<AdminEmployeesPage> createState() => _AdminEmployeesPageState();
}

class _AdminEmployeesPageState extends State<AdminEmployeesPage> {
  final _db = Supabase.instance.client;
  final _search = TextEditingController();
  bool _loading = true;
  bool _failed = false;
  List<Map<String, dynamic>> _employees = [];
  List<Map<String, dynamic>> _provinceOptions = [];
  String _province = 'all';
  String _status = 'all';
  String _department = 'all';

  static const _departments = <String>[
    'Administração',
    'Operações',
    'Recursos Humanos',
    'Finanças e Contabilidade',
    'Tecnologia e Produto',
    'Marketing e Comunicação',
    'Comercial',
    'Apoio ao Cliente',
    'Logística',
    'Segurança e Qualidade',
  ];
  static const _positions = <String, List<String>>{
    'Administração': [
      'Director-geral',
      'Director de Operações',
      'Director Administrativo',
      'Assistente Executivo',
    ],
    'Operações': [
      'Coordenador Nacional',
      'Coordenador Provincial',
      'Supervisor de Operações',
      'Despachante Operacional',
    ],
    'Recursos Humanos': [
      'Director de RH',
      'Gestor de RH',
      'Técnico de RH',
      'Recrutador',
    ],
    'Finanças e Contabilidade': [
      'Director Financeiro',
      'Contabilista',
      'Tesoureiro',
      'Assistente Financeiro',
    ],
    'Tecnologia e Produto': [
      'CTO',
      'Gestor de Produto',
      'Programador',
      'Técnico de Sistemas',
    ],
    'Marketing e Comunicação': [
      'Director de Marketing',
      'Gestor de Marketing',
      'Designer',
      'Social Media Manager',
    ],
    'Comercial': [
      'Director Comercial',
      'Gestor Comercial',
      'Representante Comercial',
    ],
    'Apoio ao Cliente': [
      'Supervisor de Suporte',
      'Agente de Suporte',
      'Gestor de Reclamações',
    ],
    'Logística': [
      'Director de Logística',
      'Coordenador Logístico',
      'Assistente de Logística',
    ],
    'Segurança e Qualidade': [
      'Gestor de Qualidade',
      'Auditor',
      'Técnico de Segurança',
    ],
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final results = await Future.wait([
        _db
            .from('company_employees')
            .select('*, provinces(name)')
            .order('created_at', ascending: false)
            .limit(1000),
        _db.from('provinces').select('id, name').order('name'),
      ]);
      if (!mounted) return;
      setState(() {
        _employees = List<Map<String, dynamic>>.from(results[0]);
        _provinceOptions = List<Map<String, dynamic>>.from(results[1]);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _search.text.trim().toLowerCase();
    return _employees.where((e) {
      final province = e['provinces'] is Map
          ? (e['provinces'] as Map)['name']?.toString() ?? ''
          : '';
      if (_province != 'all' && e['province_id']?.toString() != _province) {
        return false;
      }
      if (_status != 'all' && e['status'] != _status) {
        return false;
      }
      if (_department != 'all' && e['department'] != _department) {
        return false;
      }
      if (q.isEmpty) {
        return true;
      }
      return [
        e['full_name'],
        e['email'],
        e['phone'],
        e['position'],
        e['department'],
        province,
      ].whereType<Object>().join(' ').toLowerCase().contains(q);
    }).toList();
  }

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    showAdminSnackBar(
      context,
      message: message,
      type: error ? AdminSnackType.error : AdminSnackType.success,
    );
  }

  Future<void> _edit([Map<String, dynamic>? employee]) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _EmployeeDialog(
        employee: employee,
        departments: _departments,
        positions: _positions,
      ),
    );
    if (result == true) {
      await _load();
      _snack(
        employee == null ? 'Funcionário registado.' : 'Registo actualizado.',
      );
    }
  }

  Future<void> _changeStatus(
    Map<String, dynamic> employee,
    String status,
  ) async {
    try {
      await _db
          .from('company_employees')
          .update({
            'status': status,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', employee['id']);
      await _load();
      _snack('Estado do funcionário actualizado.');
    } catch (_) {
      _snack('Não foi possível actualizar o estado.', error: true);
    }
  }

  int _count(String status) =>
      _employees.where((e) => e['status'] == status).length;

  int get _adminAccessCount => _employees
      .where(
        (e) => e['has_admin_access'] == true && e['access_revoked_at'] == null,
      )
      .length;

  Future<void> _manageCredentials(
    Map<String, dynamic> employee, {
    required String action,
  }) async {
    final email = employee['email']?.toString().trim() ?? '';
    if (action != 'revoke_access' && email.isEmpty) {
      _snack(
        'Defina o email do funcionário antes de criar credenciais.',
        error: true,
      );
      return;
    }

    String password = '';
    if (action != 'revoke_access') {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppTheme.surfaceContainer,
          title: Text(
            action == 'create_credentials'
                ? 'Criar credenciais de acesso'
                : 'Repor senha de acesso',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Utilizador: $email'),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Senha temporária (mín. 8 caracteres)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirmar'),
            ),
          ],
        ),
      );
      password = ctrl.text.trim();
      ctrl.dispose();
      if (ok != true) return;
      if (password.length < 8) {
        _snack(
          'A senha temporária deve ter pelo menos 8 caracteres.',
          error: true,
        );
        return;
      }
    }

    try {
      final res = await _db.functions.invoke(
        'admin-manage-staff-auth',
        body: {
          'action': action,
          'employee_id': employee['id'],
          'email': email,
          'password': password,
          'admin_role': employee['admin_role'] ?? 'viewer',
          'permissions': employee['permissions'] ?? <String, dynamic>{},
          'actor_user_id': _db.auth.currentUser?.id,
        },
      );
      if (res.status >= 400) {
        throw Exception(res.data?.toString() ?? 'Falha na operação');
      }
      await _load();
      _snack(
        action == 'revoke_access'
            ? 'Acesso ao admin revogado.'
            : action == 'create_credentials'
            ? 'Credenciais criadas e vinculadas.'
            : 'Senha actualizada.',
      );
    } catch (e) {
      _snack('Erro ao gerir credenciais: ${_functionErrorMessage(e)}', error: true);
    }
  }

  String _functionErrorMessage(Object error) {
    if (error is FunctionException) {
      final details = error.details;
      if (details is Map && details['error'] != null) {
        return details['error'].toString();
      }
      if (details is String && details.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(details);
          if (decoded is Map && decoded['error'] != null) {
            return decoded['error'].toString();
          }
        } catch (_) {
          // Não é JSON: devolve o texto original.
        }
        return details;
      }
      if (error.reasonPhrase != null && error.reasonPhrase!.isNotEmpty) {
        return error.reasonPhrase!;
      }
      return 'Falha na operação (${error.status}).';
    }
    return error
        .toString()
        .replaceFirst(RegExp(r'^Exception:\s*'), '');
  }

  @override
  Widget build(BuildContext context) {
    final rows = _filtered;
    return Scaffold(
      backgroundColor: AppTheme.surface,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
        label: Text(
          'Novo funcionário',
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.fade,
          style: GoogleFonts.spaceGrotesk(
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
        extendedPadding: const EdgeInsets.symmetric(horizontal: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: AppTheme.primaryContainer,
        foregroundColor: AppTheme.onPrimaryContainer,
      ),
      body: AdminEntrance(
        key: ValueKey('admin_employees_page_entrance'),
        duration: const Duration(milliseconds: 320),
        offsetY: 12,
        child: _loading
            ? const Center(child: KuponLoader())
            : RefreshIndicator(
                color: AppTheme.primaryContainer,
                onRefresh: _load,
                child: ListView(
                  padding: EdgeInsets.all(
                    MediaQuery.sizeOf(context).width < 600 ? 16 : 24,
                  ),
                  children: [
                    _header(),
                    const SizedBox(height: 18),
                    _summary(),
                    const SizedBox(height: 18),
                    _filters(),
                    const SizedBox(height: 14),
                    if (_failed)
                      _empty(
                        'Não foi possível carregar os funcionários. Confirme se a migração de RH foi aplicada no Supabase.',
                      )
                    else if (rows.isEmpty)
                      _empty(
                        _employees.isEmpty
                            ? 'Ainda não existem funcionários registados. Adicione o primeiro membro da equipa.'
                            : 'Nenhum funcionário corresponde aos filtros.',
                      )
                    else ...[
                      Text(
                        '${rows.length} de ${_employees.length} funcionários · limite de 1.000 registos',
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 11,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ...rows.map(_employeeCard),
                    ],
                    const SizedBox(height: 80),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _header() => Row(
    children: [
      Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: AppTheme.primaryContainer.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: AppTheme.primaryContainer.withValues(alpha: .3),
          ),
        ),
        child: const Icon(
          Icons.badge_outlined,
          color: AppTheme.primaryContainer,
        ),
      ),
      const SizedBox(width: 13),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Gestão de Funcionários',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppTheme.onSurface,
              ),
            ),
            Text(
              'Cadastro, cargos, departamentos e distribuição provincial',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 11,
                color: AppTheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      IconButton(
        onPressed: _loading ? null : _load,
        tooltip: 'Actualizar',
        icon: const Icon(
          Icons.refresh_rounded,
          color: AppTheme.onSurfaceVariant,
        ),
      ),
    ],
  );

  Widget _summary() => LayoutBuilder(
    builder: (context, c) {
      final cards = [
        _metric(
          'Total registado',
          '${_employees.length}',
          Icons.groups_rounded,
          AppTheme.primaryContainer,
        ),
        _metric(
          'Activos',
          '${_count('active')}',
          Icons.check_circle_outline_rounded,
          const Color(0xFF65C49A),
        ),
        _metric(
          'De licença',
          '${_count('leave')}',
          Icons.event_busy_rounded,
          const Color(0xFFF2B84B),
        ),
        _metric(
          'Inactivos',
          '${_count('inactive')}',
          Icons.pause_circle_outline_rounded,
          const Color(0xFFE16A78),
        ),
        _metric(
          'Acesso Admin',
          '$_adminAccessCount',
          Icons.admin_panel_settings_rounded,
          AppTheme.primaryContainer,
        ),
      ];
      final columns = c.maxWidth > 1200
          ? 5
          : c.maxWidth > 620
          ? 2
          : 1;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: cards
            .map(
              (w) => SizedBox(
                width: (c.maxWidth - (columns - 1) * 10) / columns,
                child: w,
              ),
            )
            .toList(),
      );
    },
  );

  Widget _metric(String label, String value, IconData icon, Color color) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: AppTheme.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: .22)),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              value,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppTheme.onSurface,
              ),
            ),
          ],
        ),
      );

  Widget _filters() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppTheme.surfaceContainer,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppTheme.surfaceContainerHigh),
    ),
    child: Column(
      children: [
        TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          style: GoogleFonts.spaceGrotesk(
            color: AppTheme.onSurface,
            fontSize: 12,
          ),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded, size: 19),
            hintText: 'Pesquisar por nome, telefone, email, cargo ou província',
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    onPressed: () => setState(_search.clear),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
            filled: true,
            fillColor: AppTheme.inputBackground,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(9),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, c) {
            final columns = c.maxWidth < 520 ? 1 : 3;
            final width = (c.maxWidth - (columns - 1) * 10) / columns;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _drop(
                  'Província',
                  _province,
                  {
                    'all': 'Todas as províncias',
                    for (final p in _provinceOptions)
                      p['id'].toString(): p['name'].toString(),
                  },
                  width,
                  (v) => setState(() => _province = v),
                ),
                _drop(
                  'Departamento',
                  _department,
                  {'all': 'Todos', for (final d in _departments) d: d},
                  width,
                  (v) => setState(() => _department = v),
                ),
                _drop(
                  'Estado',
                  _status,
                  const {
                    'all': 'Todos',
                    'active': 'Activo',
                    'leave': 'De licença',
                    'inactive': 'Inactivo',
                  },
                  width,
                  (v) => setState(() => _status = v),
                ),
              ],
            );
          },
        ),
      ],
    ),
  );

  Widget _drop(
    String label,
    String value,
    Map<String, String> options,
    double width,
    ValueChanged<String> onChanged,
  ) => SizedBox(
    width: width,
    child: DropdownButtonFormField<String>(
      initialValue: options.containsKey(value) ? value : 'all',
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        filled: true,
        fillColor: AppTheme.inputBackground,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9),
          borderSide: BorderSide.none,
        ),
      ),
      style: GoogleFonts.spaceGrotesk(fontSize: 11, color: AppTheme.onSurface),
      dropdownColor: AppTheme.surfaceContainerHigh,
      items: options.entries
          .map(
            (e) => DropdownMenuItem(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    ),
  );

  Widget _employeeCard(Map<String, dynamic> e) {
    final province = e['provinces'] is Map
        ? (e['provinces'] as Map)['name']?.toString() ??
              'Província não definida'
        : 'Província não definida';
    final status = e['status']?.toString() ?? 'active';
    final color = status == 'active'
        ? const Color(0xFF65C49A)
        : status == 'leave'
        ? const Color(0xFFF2B84B)
        : const Color(0xFFE16A78);
    final photo = e['photo_url']?.toString() ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainer,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppTheme.surfaceContainerHigh),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final identity = Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: AppTheme.surfaceContainerHigh,
                backgroundImage: photo.isNotEmpty ? NetworkImage(photo) : null,
                child: photo.isEmpty
                    ? const Icon(
                        Icons.person_outline_rounded,
                        color: AppTheme.onSurfaceVariant,
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e['full_name']?.toString() ?? 'Sem nome',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.onSurface,
                      ),
                    ),
                    Text(
                      '${e['position'] ?? 'Cargo por definir'} · ${e['department'] ?? 'Sem departamento'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 11,
                        color: AppTheme.primaryContainer,
                      ),
                    ),
                    Text(
                      '${e['email'] ?? 'Sem email'}  ·  ${e['phone'] ?? 'Sem telefone'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 10,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          final details = Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              _tag(Icons.location_on_outlined, province),
              _tag(
                Icons.apartment_rounded,
                e['department']?.toString() ?? 'Sem departamento',
              ),
              _tag(
                Icons.badge_outlined,
                e['employment_type'] == 'permanent'
                    ? 'Efetivo'
                    : e['employment_type'] == 'contract'
                    ? 'Contrato'
                    : 'Temporário',
              ),
              _tag(
                Icons.admin_panel_settings_outlined,
                adminRoleLabel(e['admin_role']?.toString()),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status == 'active'
                      ? 'ACTIVO'
                      : status == 'leave'
                      ? 'DE LICENÇA'
                      : 'INACTIVO',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ],
          );
          final actions = Wrap(
            alignment: WrapAlignment.end,
            spacing: 2,
            children: [
              IconButton(
                tooltip: e['auth_user_id'] == null
                    ? 'Criar credenciais admin'
                    : 'Repor senha admin',
                onPressed: () => _manageCredentials(
                  e,
                  action: e['auth_user_id'] == null
                      ? 'create_credentials'
                      : 'reset_password',
                ),
                icon: Icon(
                  e['auth_user_id'] == null
                      ? Icons.key_rounded
                      : Icons.lock_reset_rounded,
                  color: const Color(0xFFF2B84B),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Alterar estado',
                icon: const Icon(
                  Icons.more_horiz_rounded,
                  color: AppTheme.onSurfaceVariant,
                ),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'active',
                    child: Text('Marcar activo'),
                  ),
                  const PopupMenuItem(
                    value: 'leave',
                    child: Text('Colocar de licença'),
                  ),
                  const PopupMenuItem(
                    value: 'inactive',
                    child: Text('Desactivar funcionário'),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: e['auth_user_id'] == null
                        ? 'create_credentials'
                        : 'reset_password',
                    child: Text(
                      e['auth_user_id'] == null
                          ? 'Criar credenciais admin'
                          : 'Repor senha admin',
                    ),
                  ),
                  if (e['has_admin_access'] == true)
                    const PopupMenuItem(
                      value: 'revoke_access',
                      child: Text('Revogar acesso admin'),
                    ),
                ],
                onSelected: (v) {
                  if (v == 'create_credentials' ||
                      v == 'reset_password' ||
                      v == 'revoke_access') {
                    _manageCredentials(e, action: v);
                  } else {
                    _changeStatus(e, v);
                  }
                },
              ),
              IconButton(
                tooltip: 'Editar funcionário e cargo',
                onPressed: () => _edit(e),
                icon: const Icon(
                  Icons.edit_outlined,
                  color: AppTheme.primaryContainer,
                ),
              ),
            ],
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: identity),
                  actions,
                ],
              ),
              const SizedBox(height: 11),
              details,
            ],
          );
        },
      ),
    );
  }

  Widget _tag(IconData icon, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: AppTheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: AppTheme.onSurfaceVariant),
        const SizedBox(width: 5),
        Text(
          label,
          style: GoogleFonts.spaceGrotesk(
            fontSize: 10,
            color: AppTheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
  Widget _empty(String text) => Container(
    padding: const EdgeInsets.all(28),
    decoration: BoxDecoration(
      color: AppTheme.surfaceContainer,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      children: [
        const Icon(
          Icons.badge_outlined,
          size: 34,
          color: AppTheme.onSurfaceVariant,
        ),
        const SizedBox(height: 10),
        Text(
          text,
          textAlign: TextAlign.center,
          style: GoogleFonts.spaceGrotesk(
            fontSize: 12,
            color: AppTheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}

String adminRoleLabel(String? role) {
  switch (role) {
    case 'super_admin':
      return 'Super Admin';
    case 'ops_manager':
      return 'Gestor de Operações';
    case 'finance_admin':
      return 'Admin Financeiro';
    case 'support_lead':
      return 'Chefe de Suporte';
    case 'viewer':
      return 'Consulta (Viewer)';
    default:
      return role?.toString() ?? 'Viewer';
  }
}

class _EmployeeDialog extends StatefulWidget {
  final Map<String, dynamic>? employee;
  final List<String> departments;
  final Map<String, List<String>> positions;
  const _EmployeeDialog({
    required this.employee,
    required this.departments,
    required this.positions,
  });
  @override
  State<_EmployeeDialog> createState() => _EmployeeDialogState();
}

class _EmployeeDialogState extends State<_EmployeeDialog> {
  final _db = Supabase.instance.client;
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.employee?['full_name']?.toString() ?? '',
  );
  late final _email = TextEditingController(
    text: widget.employee?['email']?.toString() ?? '',
  );
  late final _phone = TextEditingController(
    text: widget.employee?['phone']?.toString() ?? '',
  );
  late String? _photoUrl = widget.employee?['photo_url']?.toString();
  Uint8List? _photoBytes;
  String? _photoExt;
  bool _uploadingPhoto = false;
  late final _notes = TextEditingController(
    text: widget.employee?['notes']?.toString() ?? '',
  );
  late String _department =
      widget.employee?['department']?.toString() ?? 'Operações';
  late String _position =
      widget.employee?['position']?.toString() ?? 'Coordenador Provincial';
  late String _type =
      widget.employee?['employment_type']?.toString() ?? 'permanent';
  late String _status = widget.employee?['status']?.toString() ?? 'active';
  late String _adminRole =
      widget.employee?['admin_role']?.toString() ?? 'viewer';
  late String? _provinceId = widget.employee?['province_id']?.toString();
  List<Map<String, dynamic>> _provinces = [];
  bool _loading = true, _saving = false;
  @override
  void initState() {
    super.initState();
    _loadProvinces();
  }

  Future<void> _loadProvinces() async {
    try {
      final rows = await _db.from('provinces').select('id,name').order('name');
      if (mounted) {
        setState(() => _provinces = List<Map<String, dynamic>>.from(rows));
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Imagens',
          extensions: ['jpg', 'jpeg', 'png', 'webp'],
        ),
      ],
    );
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    final ext = file.name.contains('.')
        ? file.name.split('.').last.toLowerCase()
        : 'jpg';
    setState(() {
      _photoBytes = bytes;
      _photoExt = ext == 'jpeg' ? 'jpg' : ext;
    });
  }

  Future<String?> _uploadPhotoIfNeeded() async {
    if (_photoBytes == null) return _photoUrl;
    setState(() => _uploadingPhoto = true);
    try {
      final ext = _photoExt ?? 'jpg';
      final path =
          'employees/${DateTime.now().millisecondsSinceEpoch}_${_db.auth.currentUser?.id ?? 'staff'}.$ext';
      final mime = ext == 'png'
          ? 'image/png'
          : ext == 'webp'
          ? 'image/webp'
          : 'image/jpeg';
      await _db.storage
          .from('public-assets')
          .uploadBinary(
            path,
            _photoBytes!,
            fileOptions: FileOptions(contentType: mime, upsert: true),
          );
      return _db.storage.from('public-assets').getPublicUrl(path);
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final uploadedPhotoUrl = await _uploadPhotoIfNeeded();
      final data = <String, dynamic>{
        'full_name': _name.text.trim(),
        'email': _email.text.trim().isEmpty ? null : _email.text.trim(),
        'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        'photo_url': (uploadedPhotoUrl == null || uploadedPhotoUrl.isEmpty)
            ? null
            : uploadedPhotoUrl,
        'department': _department,
        'position': _position,
        'province_id': _provinceId == null || _provinceId!.isEmpty
            ? null
            : _provinceId,
        'employment_type': _type,
        'status': _status,
        'admin_role': _adminRole,
        'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (widget.employee == null) {
        data['created_by'] = _db.auth.currentUser?.id;
        await _db.from('company_employees').insert(data);
      } else {
        await _db
            .from('company_employees')
            .update(data)
            .eq('id', widget.employee!['id']);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showAdminSnackBar(
          context,
          message: 'Não foi possível guardar. Verifique a migração e os dados.',
          type: AdminSnackType.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: AppTheme.surfaceContainer,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: AppTheme.surfaceContainerHigh),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 12, 14),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryContainer.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: AppTheme.primaryContainer.withValues(alpha: .3),
                    ),
                  ),
                  child: Icon(
                    widget.employee == null
                        ? Icons.person_add_alt_1_rounded
                        : Icons.edit_rounded,
                    size: 19,
                    color: AppTheme.primaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.employee == null
                            ? 'Registar funcionário'
                            : 'Editar funcionário',
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.onSurface,
                        ),
                      ),
                      Text(
                        widget.employee == null
                            ? 'Dados pessoais, departamento e afectação'
                            : 'Actualizar cargo, estado e observações',
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 11,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _saving
                      ? null
                      : () => Navigator.pop(context, false),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppTheme.surfaceContainerHigh),
          Flexible(
            child: _loading
                ? const Center(child: KuponLoader())
                : Form(
                    key: _form,
                    child: ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        _field(_name, 'Nome completo', required: true),
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (context, c) {
                            final wide = c.maxWidth > 450;
                            final a = _field(_email, 'Email');
                            final b = _field(_phone, 'Telefone');
                            return wide
                                ? Row(
                                    children: [
                                      Expanded(child: a),
                                      const SizedBox(width: 10),
                                      Expanded(child: b),
                                    ],
                                  )
                                : Column(
                                    children: [
                                      a,
                                      const SizedBox(height: 12),
                                      b,
                                    ],
                                  );
                          },
                        ),
                        const SizedBox(height: 12),
                        _photoPickerField(),
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (context, c) {
                            final wide = c.maxWidth > 450;
                            final a = _select(
                              'Departamento',
                              _department,
                              widget.departments.map((v) => (v, v)).toList(),
                              (v) {
                                setState(() => _department = v);
                                final opts = widget.positions[v] ?? [];
                                if (!opts.contains(_position) &&
                                    opts.isNotEmpty) {
                                  _position = opts.first;
                                }
                              },
                            );
                            final b = _select(
                              'Cargo / função',
                              _position,
                              (widget.positions[_department] ?? [])
                                  .map((v) => (v, v))
                                  .toList(),
                              (v) => setState(() => _position = v),
                            );
                            return wide
                                ? Row(
                                    children: [
                                      Expanded(child: a),
                                      const SizedBox(width: 10),
                                      Expanded(child: b),
                                    ],
                                  )
                                : Column(
                                    children: [
                                      a,
                                      const SizedBox(height: 12),
                                      b,
                                    ],
                                  );
                          },
                        ),
                        const SizedBox(height: 12),
                        _select(
                          'Província de afectação (vazio = todas)',
                          _provinceId ?? '',
                          _provinces
                              .map(
                                (p) =>
                                    (p['id'].toString(), p['name'].toString()),
                              )
                              .toList(),
                          (v) => setState(() => _provinceId = v),
                          hint: 'Seleccionar província',
                          allowEmpty: true,
                        ),
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (context, c) {
                            final wide = c.maxWidth > 450;
                            final a = _select('Vínculo', _type, const [
                              ('permanent', 'Efetivo'),
                              ('contract', 'Contrato'),
                              ('temporary', 'Temporário'),
                            ], (v) => setState(() => _type = v));
                            final b = _select('Estado', _status, const [
                              ('active', 'Activo'),
                              ('leave', 'De licença'),
                              ('inactive', 'Inactivo'),
                            ], (v) => setState(() => _status = v));
                            return wide
                                ? Row(
                                    children: [
                                      Expanded(child: a),
                                      const SizedBox(width: 10),
                                      Expanded(child: b),
                                    ],
                                  )
                                : Column(
                                    children: [
                                      a,
                                      const SizedBox(height: 12),
                                      b,
                                    ],
                                  );
                          },
                        ),
                        const SizedBox(height: 12),
                        _select(
                          'Papel no painel admin (RBAC)',
                          _adminRole,
                          [
                            ('viewer', 'Consulta (Viewer) — apenas leitura'),
                            ('support_lead', 'Chefe de Suporte'),
                            ('ops_manager', 'Gestor de Operações'),
                            ('finance_admin', 'Admin Financeiro'),
                            if (AdminAccess.instance.role == 'super_admin')
                              ('super_admin', 'Super Admin — acesso total'),
                          ],
                          (v) => setState(() => _adminRole = v),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _notes,
                          maxLines: 3,
                          style: GoogleFonts.spaceGrotesk(
                            color: AppTheme.onSurface,
                            fontSize: 12,
                          ),
                          decoration: _decoration('Observações'),
                        ),
                      ],
                    ),
                  ),
          ),
          const Divider(height: 1, color: AppTheme.surfaceContainerHigh),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            decoration: const BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(18)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _saving
                      ? null
                      : () => Navigator.pop(context, false),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.onSurfaceVariant,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                  child: const Text('Cancelar'),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FilledButton.icon(
                    onPressed: _saving || _loading ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryContainer,
                      foregroundColor: AppTheme.onPrimaryContainer,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_rounded, size: 18),
                    label: Text(
                      'Guardar funcionário',
                      style: GoogleFonts.spaceGrotesk(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
  Widget _photoPickerField() {
    final hasBytes = _photoBytes != null;
    final hasUrl = _photoUrl != null && _photoUrl!.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.inputBackground,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: AppTheme.surfaceContainerHigh,
            backgroundImage: hasBytes
                ? MemoryImage(_photoBytes!)
                : hasUrl
                ? NetworkImage(_photoUrl!)
                : null,
            child: !hasBytes && !hasUrl
                ? const Icon(
                    Icons.person_outline_rounded,
                    color: AppTheme.onSurfaceVariant,
                  )
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Fotografia do funcionário',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.onSurface,
                  ),
                ),
                Text(
                  _uploadingPhoto
                      ? 'A enviar imagem...'
                      : hasBytes
                      ? 'Nova imagem selecionada'
                      : hasUrl
                      ? 'Imagem guardada no perfil'
                      : 'JPG, PNG ou WEBP',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 10,
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (hasBytes || hasUrl)
            IconButton(
              tooltip: 'Remover fotografia',
              onPressed: _saving || _uploadingPhoto
                  ? null
                  : () => setState(() {
                      _photoBytes = null;
                      _photoExt = null;
                      _photoUrl = null;
                    }),
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 19,
                color: AppTheme.onSurfaceVariant,
              ),
            ),
          OutlinedButton.icon(
            onPressed: _saving || _uploadingPhoto ? null : _pickPhoto,
            icon: const Icon(Icons.photo_library_outlined, size: 17),
            label: Text(hasBytes || hasUrl ? 'Alterar' : 'Escolher'),
          ),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController c,
    String label, {
    bool required = false,
  }) => TextFormField(
    controller: c,
    style: GoogleFonts.spaceGrotesk(color: AppTheme.onSurface, fontSize: 12),
    validator: (v) => required && (v == null || v.trim().isEmpty)
        ? 'Campo obrigatório'
        : null,
    decoration: _decoration(label),
  );
  InputDecoration _decoration(String label) => InputDecoration(
    labelText: label,
    isDense: true,
    filled: true,
    fillColor: AppTheme.inputBackground,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: BorderSide.none,
    ),
  );
  Widget _select(
    String label,
    String value,
    List<(String, String)> options,
    ValueChanged<String> onChanged, {
    String? hint,
    bool allowEmpty = false,
  }) => DropdownButtonFormField<String>(
    initialValue: options.any((o) => o.$1 == value) ? value : null,
    isExpanded: true,
    decoration: _decoration(label),
    hint: hint == null ? null : Text(hint),
    dropdownColor: AppTheme.surfaceContainerHigh,
    style: GoogleFonts.spaceGrotesk(color: AppTheme.onSurface, fontSize: 12),
    items: [
      if (allowEmpty)
        const DropdownMenuItem(value: '', child: Text('Não definida')),
      ...options.map(
        (o) => DropdownMenuItem(
          value: o.$1,
          child: Text(o.$2, overflow: TextOverflow.ellipsis),
        ),
      ),
    ],
    onChanged: (v) {
      if (v != null) onChanged(v);
    },
  );
}
