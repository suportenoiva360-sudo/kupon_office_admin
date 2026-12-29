import 'package:supabase_flutter/supabase_flutter.dart';

/// Operações administrativas do sistema de Delivery.
/// Toda a validação de permissões, preços e estados é feita nas RPCs/RLS do
/// servidor.
class DeliveryAdminRepository {
  DeliveryAdminRepository._();
  static final instance = DeliveryAdminRepository._();

  final SupabaseClient _db = Supabase.instance.client;

  /// Lista global de entregas com dados de passageiro e estafeta.
  Future<List<Map<String, dynamic>>> listDeliveries({
    String? status,
    String? search,
    int limit = 300,
  }) async {
    final res = await _db.rpc(
      'admin_list_delivery_requests',
      params: {
        'p_status': status,
        'p_search': search,
        'p_limit': limit,
      },
    );
    if (res is! List) return const [];
    return res
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  /// Métricas agregadas das entregas.
  Future<Map<String, dynamic>> getMetrics() async {
    final res = await _db.rpc('admin_delivery_metrics');
    if (res is Map) return Map<String, dynamic>.from(res);
    return const {};
  }

  Future<List<Map<String, dynamic>>> getTariffs() async {
    final rows = await _db
        .from('delivery_tariffs')
        .select()
        .order('base_fare');
    return List<Map<String, dynamic>>.from(rows);
  }

  /// Actualiza um tarifário de entrega. A RLS só permite a administradores.
  Future<void> updateTariff({
    required String size,
    required int baseFare,
    required int perKm,
    required int perMinute,
    required int minimumFare,
    required int commissionPercentage,
    required bool isActive,
  }) async {
    await _db
        .from('delivery_tariffs')
        .update({
          'base_fare': baseFare,
          'per_km': perKm,
          'per_minute': perMinute,
          'minimum_fare': minimumFare,
          'commission_percentage': commissionPercentage,
          'is_active': isActive,
        })
        .eq('size', size);
  }

  /// Cancela uma entrega (pendente ou aceite). Se paga pela carteira KupON, o
  /// servidor reembolsa integralmente o passageiro.
  Future<Map<String, dynamic>> cancelDelivery(
    String id, {
    String? reason,
  }) async {
    final res = await _db.rpc(
      'cancel_delivery_request',
      params: {
        'p_delivery_id': id,
        'p_reason': reason ?? 'Cancelada pelo administrador',
      },
    );
    if (res is Map) return Map<String, dynamic>.from(res);
    return const {};
  }
}
