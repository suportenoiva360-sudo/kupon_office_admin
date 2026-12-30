import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Permissões do utilizador autenticado no painel admin (RBAC).
///
/// A fonte de verdade é o servidor (`public.admin_my_access()`), que lê o
/// papel (`company_employees.admin_role`) e os overrides `extra`/`deny`.
/// O UI usa apenas para esconder/redirecionar; as policies RLS e RPCs são a
/// barreira de segurança real.
class AdminAccess extends ChangeNotifier {
  AdminAccess._();

  static final AdminAccess instance = AdminAccess._();

  bool _loaded = false;
  bool _loading = false;
  bool _isAdmin = false;
  String _role = '';
  String? _provinceId;
  String? _provinceName;
  final Set<String> _permissions = <String>{};
  Future<void>? _inFlight;

  bool get loaded => _loaded;
  bool get loading => _loading;
  bool get isAdmin => _isAdmin;
  String get role => _role;
  String? get provinceId => _provinceId;
  String? get provinceName => _provinceName;

  /// Verdadeiro se o funcionário está limitado a uma província no servidor.
  bool get isProvinceScoped => _provinceId != null;
  Set<String> get permissions => Set.unmodifiable(_permissions);

  String get roleLabel {
    switch (_role) {
      case 'super_admin':
        return 'SUPER ADMIN';
      case 'ops_manager':
        return 'GESTOR DE OPERAÇÕES';
      case 'finance_admin':
        return 'ADMIN FINANCEIRO';
      case 'support_lead':
        return 'CHEFE DE SUPORTE';
      case 'viewer':
        return 'CONSULTA (VIEWER)';
      default:
        return _role.isEmpty ? 'SEM ACESSO' : _role.toUpperCase();
    }
  }

  bool has(String permission) {
    if (!_isAdmin) return false;
    if (_permissions.contains(permission)) return true;
    if (permission.endsWith('.view')) {
      final module = permission.substring(0, permission.length - 5);
      return _permissions.contains('$module.manage');
    }
    return false;
  }

  Future<void> load({bool force = false}) {
    if (_loaded && !force) return Future<void>.value();
    if (_inFlight != null) return _inFlight!;
    _inFlight = _doLoad();
    return _inFlight!.whenComplete(() => _inFlight = null);
  }

  Future<void> _doLoad() async {
    _loading = true;
    notifyListeners();
    try {
      final data = await Supabase.instance.client.rpc('admin_my_access');
      final map = data is Map ? Map<String, dynamic>.from(data) : const {};
      _isAdmin = map['is_admin'] == true;
      _role = map['role']?.toString() ?? '';
      _provinceId = map['province_id']?.toString();
      _provinceName = map['province_name']?.toString();
      final raw = map['permissions'];
      _permissions
        ..clear()
        ..addAll(
          raw is List ? raw.map((e) => e.toString()) : const <String>[],
        );
    } catch (_) {
      // Fallback conservador se a migração existir mas a chamada falhar por
      // rede/sessão: sem permissões.
      _isAdmin = false;
      _role = '';
      _provinceId = null;
      _provinceName = null;
      _permissions.clear();
    } finally {
      _loaded = true;
      _loading = false;
      notifyListeners();
    }
  }

  void reset() {
    _loaded = false;
    _loading = false;
    _isAdmin = false;
    _role = '';
    _provinceId = null;
    _provinceName = null;
    _permissions.clear();
    notifyListeners();
  }
}
