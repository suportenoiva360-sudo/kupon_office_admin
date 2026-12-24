import 'package:supabase_flutter/supabase_flutter.dart';

/// Operações administrativas isoladas dos contratos de rota.
/// Toda a validação financeira e de elegibilidade é feita nas RPCs do servidor.
class ContractsAdminRepository {
  ContractsAdminRepository._();
  static final instance = ContractsAdminRepository._();

  final SupabaseClient _db = Supabase.instance.client;

  Future<List<Map<String, dynamic>>> getRoutes() async {
    final rows = await _db
        .from('contract_routes')
        .select()
        .order('province')
        .order('departure_time');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> getEnrollments() async {
    final rows = await _db
        .from('contract_enrollments')
        .select(
          '*, contract_routes(province, origin_name, destination_name, departure_time, service_days), contract_runs(status)',
        )
        .order('created_at', ascending: false)
        .limit(300);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> saveRoute(Map<String, dynamic> values, {String? id}) async {
    if (id == null) {
      await _db.from('contract_routes').insert(values);
    } else {
      await _db.from('contract_routes').update(values).eq('id', id);
    }
  }

  Future<void> setRouteActive(String id, bool active) async {
    await _db
        .from('contract_routes')
        .update({'is_active': active})
        .eq('id', id);
  }

  /// Arquiva a rota em vez de a apagar: preserva reservas e recibos históricos.
  Future<void> deleteRoute(String id) async {
    await _db.from('contract_routes').update({'is_active': false}).eq('id', id);
  }

  Future<List<Map<String, dynamic>>> getDrivers() async {
    final rows = await _db
        .from('drivers')
        .select(
          'id, user_id, category, rating, total_trips, province_id, is_online, users!inner(name, phone, photo_url, role), provinces(name)',
        )
        .eq('is_approved', true)
        .not('users.role', 'eq', 'admin')
        .order('id')
        .limit(1000);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<Map<String, dynamic>> confirmAgentPayment({
    required String enrollmentId,
    required String paymentReference,
  }) async {
    final result = await _db.rpc(
      'admin_confirm_contract_agent_payment',
      params: {
        'p_enrollment_id': enrollmentId,
        'p_payment_reference': paymentReference,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  Future<Map<String, dynamic>> refundEnrollment({
    required String enrollmentId,
    required int amountKz,
    required String method,
    required String reason,
    String? paymentReference,
  }) async {
    final result = await _db.rpc(
      'admin_refund_contract_enrollment',
      params: {
        'p_enrollment_id': enrollmentId,
        'p_amount_kz': amountKz,
        'p_refund_method': method,
        'p_reason': reason,
        'p_payment_reference': paymentReference,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  Future<Map<String, dynamic>> replaceDriver({
    required String enrollmentId,
    required String driverId,
    required String reason,
  }) async {
    final result = await _db.rpc(
      'admin_replace_contract_driver',
      params: {
        'p_enrollment_id': enrollmentId,
        'p_new_driver_id': driverId,
        'p_reason': reason,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  Future<Map<String, dynamic>> assignDriverToRun({
    required String runId,
    required String driverId,
    required String reason,
  }) async {
    final result = await _db.rpc(
      'admin_assign_contract_driver_to_run',
      params: {'p_run_id': runId, 'p_driver_id': driverId, 'p_reason': reason},
    );
    return Map<String, dynamic>.from(result as Map);
  }

  Future<List<Map<String, dynamic>>> getPayoutLedger() async {
    final rows = await _db
        .from('contract_payout_ledger')
        .select('*, drivers(id, user_id)')
        .order('payout_date', ascending: false)
        .limit(500);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> getRuns() async {
    final rows = await _db
        .from('contract_runs')
        .select(
          '*, contract_routes(province, origin_name, destination_name, departure_time, return_time)',
        )
        .order('service_start_date', ascending: false)
        .limit(300);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> getRefunds(String enrollmentId) async {
    final rows = await _db
        .from('contract_refunds')
        .select()
        .eq('enrollment_id', enrollmentId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<Map<String, dynamic>> getPricingSettings() async {
    final rows = await _db
        .from('kupon_settings')
        .select('key,value')
        .inFilter('key', [
          'contract_platform_fee_type',
          'contract_platform_fee_value',
          'contract_wallet_discount_pct',
        ]);
    final raw = <String, dynamic>{};
    for (final row in rows) {
      raw[row['key'] as String] = row['value'];
    }
    return {
      'platform_fee_type': (raw['contract_platform_fee_type'] ?? 'percentage')
          .toString(),
      'platform_fee_value': _asNum(raw['contract_platform_fee_value']),
      'wallet_discount_pct': _asNum(raw['contract_wallet_discount_pct']),
    };
  }

  Future<void> savePricingSettings({
    required String feeType,
    required num feeValue,
    required num walletDiscountPct,
  }) async {
    final normalizedType = feeType == 'fixed_kz' ? 'fixed_kz' : 'percentage';
    final safeFeeValue = feeValue < 0
        ? 0
        : (normalizedType == 'percentage' && feeValue > 100 ? 100 : feeValue);
    final safeDiscount = walletDiscountPct.clamp(0, 100);
    for (final value in [
      {'key': 'contract_platform_fee_type', 'value': normalizedType},
      {'key': 'contract_platform_fee_value', 'value': safeFeeValue},
      {'key': 'contract_wallet_discount_pct', 'value': safeDiscount},
    ]) {
      await _db.from('kupon_settings').upsert(value, onConflict: 'key');
    }
  }

  num _asNum(dynamic value) {
    if (value is num) return value;
    final text = value?.toString().replaceAll('"', '').trim() ?? '';
    return num.tryParse(text) ?? 0;
  }
}
