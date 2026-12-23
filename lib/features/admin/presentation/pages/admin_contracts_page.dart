import 'package:material_ui/material_ui.dart';
import 'package:kupon_office_admin/app/theme/app_theme.dart';
import 'package:kupon_office_admin/repositories/contracts_admin_repository.dart';

/// Gestão de Contratos de Rota no Admin (sem alterar Assinaturas).
class AdminContractsPage extends StatefulWidget {
  const AdminContractsPage({super.key});

  @override
  State<AdminContractsPage> createState() => _AdminContractsPageState();
}

class _AdminContractsPageState extends State<AdminContractsPage>
    with SingleTickerProviderStateMixin {
  final _repo = ContractsAdminRepository.instance;
  late final TabController _tabController;

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _routes = [];
  List<Map<String, dynamic>> _enrollments = [];
  List<Map<String, dynamic>> _drivers = [];
  List<Map<String, dynamic>> _runs = [];

  final _feeValueCtrl = TextEditingController();
  final _discountCtrl = TextEditingController();
  String _feeType = 'percentage';
  bool _savingSettings = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _feeValueCtrl.dispose();
    _discountCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _repo.getRoutes(),
        _repo.getEnrollments(),
        _repo.getDrivers(),
        _repo.getRuns(),
        _repo.getPricingSettings(),
      ]);
      if (!mounted) return;
      final settings = Map<String, dynamic>.from(results[4] as Map);
      setState(() {
        _routes = List<Map<String, dynamic>>.from(results[0] as List);
        _enrollments = List<Map<String, dynamic>>.from(results[1] as List);
        _drivers = List<Map<String, dynamic>>.from(results[2] as List);
        _runs = List<Map<String, dynamic>>.from(results[3] as List);
        _feeType = settings['platform_fee_type']?.toString() ?? 'percentage';
        if (_feeType != 'percentage' && _feeType != 'fixed_kz') {
          _feeType = 'percentage';
        }
        _feeValueCtrl.text = _formatNumber(settings['platform_fee_value']);
        _discountCtrl.text = _formatNumber(settings['wallet_discount_pct']);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Não foi possível carregar os contratos: $e';
      });
    }
  }

  String _formatNumber(dynamic value) {
    final n = (value as num?) ?? num.tryParse(value?.toString() ?? '') ?? 0;
    if (n == n.roundToDouble()) return n.round().toString();
    return n.toString();
  }

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? AppTheme.errorContainer : null,
      ),
    );
  }

  String _money(dynamic value) {
    final n = (value as num?)?.round() ?? 0;
    final digits = n.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
      buffer.write(digits[i]);
    }
    return '${n < 0 ? '-' : ''}${buffer.toString()} Kz';
  }

  String _driverLabel(String? id) {
    if (id == null || id.isEmpty) return 'Sem motorista';
    for (final d in _drivers) {
      if (d['id']?.toString() == id) {
        final users = d['users'];
        final name = users is Map ? users['name']?.toString() : null;
        return name != null && name.isNotEmpty
            ? name
            : 'Motorista ${id.substring(0, id.length > 8 ? 8 : id.length)}';
      }
    }
    return 'Motorista ${id.substring(0, id.length > 8 ? 8 : id.length)}';
  }

  String _statusLabel(String status) => switch (status) {
    'active' => 'ACTIVO',
    'pending_agent' => 'PENDENTE',
    'cancelled' => 'CANCELADO',
    'expired' => 'EXPIRADO',
    'waitlisted' => 'LISTA DE ESPERA',
    'completed' => 'CONCLUÍDO',
    _ => status.toUpperCase(),
  };

  Color _statusColor(String status) => switch (status) {
    'active' => Colors.green,
    'pending_agent' => Colors.orange,
    'completed' => Colors.blue,
    'cancelled' || 'expired' => Colors.red,
    _ => Colors.grey,
  };

  bool _canRefund(Map<String, dynamic> e) {
    final status = e['status']?.toString() ?? '';
    if (!['active', 'cancelled', 'completed'].contains(status)) return false;
    if (e['paid_at'] == null) return false;
    final ref = e['payment_reference']?.toString().trim() ?? '';
    if (ref.isEmpty) return false;
    final paid = ((e['gross_amount_kz'] as num?)?.toInt() ?? 0) -
        ((e['discount_kz'] as num?)?.toInt() ?? 0);
    final refunded = (e['refunded_total_kz'] as num?)?.toInt() ?? 0;
    return paid > 0 && refunded < paid;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        backgroundColor: AppTheme.surface,
        elevation: 0,
        title: const Text('Contratos de Rota'),
        actions: [
          IconButton(
            onPressed: _loadAll,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Actualizar',
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: AppTheme.primaryContainer,
          unselectedLabelColor: Colors.white70,
          indicatorColor: AppTheme.primaryContainer,
          tabs: const [
            Tab(icon: Icon(Icons.route_outlined), text: 'Rotas'),
            Tab(icon: Icon(Icons.percent_rounded), text: 'Preços'),
            Tab(icon: Icon(Icons.receipt_long_outlined), text: 'Inscrições'),
            Tab(icon: Icon(Icons.groups_outlined), text: 'Saídas'),
          ],
        ),
      ),
      floatingActionButton: _tabController.index == 0
          ? FloatingActionButton.extended(
              onPressed: () => _editRouteDialog(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Nova rota'),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _loadAll,
                      child: const Text('Tentar novamente'),
                    ),
                  ],
                ),
              ),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                _buildRoutesTab(),
                _buildPricingTab(),
                _buildEnrollmentsTab(),
                _buildRunsTab(),
              ],
            ),
    );
  }

  // ---------------------------------------------------------------- Rotas
  Widget _buildRoutesTab() {
    if (_routes.isEmpty) {
      return const Center(child: Text('Sem rotas registadas.'));
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        itemCount: _routes.length,
        itemBuilder: (context, index) => _routeCard(_routes[index]),
      ),
    );
  }

  Widget _routeCard(Map<String, dynamic> route) {
    final active = route['is_active'] == true;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${route['origin_name']} → ${route['destination_name']}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Switch(
                  value: active,
                  onChanged: (value) => _toggleRoute(route, value),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${route['province']} • Ida ${route['departure_time']} • Volta ${route['return_time']}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(
              '${route['max_seats']} lugares • quórum ${route['min_quorum_pct']}% • ${route['service_days']} dias • ${_money(route['min_price_kz'])}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Taxa/desconto definidos em Preços (fonte única no servidor).',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Colors.white54,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () => _editRouteDialog(route: route),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Editar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleRoute(Map<String, dynamic> route, bool active) async {
    try {
      await _repo.setRouteActive(route['id'].toString(), active);
      await _loadAll();
      _snack(active ? 'Rota activada.' : 'Rota desactivada.');
    } catch (e) {
      _snack('Não foi possível actualizar a rota: $e', error: true);
    }
  }

  Future<void> _editRouteDialog({Map<String, dynamic>? route}) async {
    final isNew = route == null;
    final originCtrl = TextEditingController(
      text: route?['origin_name']?.toString() ?? '',
    );
    final destCtrl = TextEditingController(
      text: route?['destination_name']?.toString() ?? '',
    );
    final provinceCtrl = TextEditingController(
      text: route?['province']?.toString() ?? 'Luanda',
    );
    final departureCtrl = TextEditingController(
      text: _timeValue(route?['departure_time'], '06:00'),
    );
    final returnCtrl = TextEditingController(
      text: _timeValue(route?['return_time'], '18:00'),
    );
    final seatsCtrl = TextEditingController(
      text: (route?['max_seats'] ?? 16).toString(),
    );
    final quorumCtrl = TextEditingController(
      text: (route?['min_quorum_pct'] ?? 50).toString(),
    );
    final priceCtrl = TextEditingController(
      text: (route?['min_price_kz'] ?? 0).toString(),
    );
    final daysCtrl = TextEditingController(
      text: (route?['service_days'] ?? 30).toString(),
    );
    String? formError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(isNew ? 'Nova rota de contrato' : 'Editar rota'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: originCtrl,
                    decoration: const InputDecoration(labelText: 'Origem'),
                  ),
                  TextField(
                    controller: destCtrl,
                    decoration: const InputDecoration(labelText: 'Destino'),
                  ),
                  TextField(
                    controller: provinceCtrl,
                    decoration: const InputDecoration(labelText: 'Província'),
                  ),
                  TextField(
                    controller: departureCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Hora de ida (HH:MM)',
                    ),
                  ),
                  TextField(
                    controller: returnCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Hora de volta (HH:MM)',
                    ),
                  ),
                  TextField(
                    controller: seatsCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Lugares'),
                  ),
                  TextField(
                    controller: quorumCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Quórum mínimo (%)',
                    ),
                  ),
                  TextField(
                    controller: priceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Preço base (Kz)',
                    ),
                  ),
                  TextField(
                    controller: daysCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Duração do serviço (dias)',
                    ),
                  ),
                  if (formError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      formError!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () async {
                final origin = originCtrl.text.trim();
                final dest = destCtrl.text.trim();
                final province = provinceCtrl.text.trim();
                final seats = int.tryParse(seatsCtrl.text.trim());
                final quorum = int.tryParse(quorumCtrl.text.trim());
                final price = int.tryParse(priceCtrl.text.trim());
                final days = int.tryParse(daysCtrl.text.trim());
                final dep = _normalizeTime(departureCtrl.text);
                final ret = _normalizeTime(returnCtrl.text);
                if (origin.isEmpty ||
                    dest.isEmpty ||
                    province.isEmpty ||
                    dep == null ||
                    ret == null ||
                    seats == null ||
                    seats <= 0 ||
                    quorum == null ||
                    quorum < 1 ||
                    quorum > 100 ||
                    price == null ||
                    price < 0 ||
                    days == null ||
                    days < 1 ||
                    days > 366) {
                  setDialogState(
                    () => formError =
                        'Preencha todos os campos com valores válidos (horas HH:MM).',
                  );
                  return;
                }
                try {
                  await _repo.saveRoute(
                    {
                      'origin_name': origin,
                      'destination_name': dest,
                      'province': province,
                      'departure_time': dep,
                      'return_time': ret,
                      'max_seats': seats,
                      'min_quorum_pct': quorum,
                      'min_price_kz': price,
                      'service_days': days,
                      if (isNew) 'is_active': true,
                    },
                    id: route?['id']?.toString(),
                  );
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, true);
                  }
                } catch (e) {
                  setDialogState(
                    () => formError = 'Não foi possível guardar: $e',
                  );
                }
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      await _loadAll();
      _snack(isNew ? 'Rota criada.' : 'Rota actualizada.');
    }
  }

  String _timeValue(dynamic value, String fallback) {
    final text = value?.toString() ?? '';
    if (text.isEmpty) return fallback;
    return text.length >= 5 ? text.substring(0, 5) : text;
  }

  String? _normalizeTime(String input) {
    final parts = input.trim().split(':');
    if (parts.length < 2 || parts.length > 3) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:00';
  }

  // ---------------------------------------------------------------- Preços
  Widget _buildPricingTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Regras globais de comissão e desconto',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 6),
                Text(
                  'Estes valores vivem em kupon_settings e são lidos directamente pelas RPCs no servidor. O cliente não envia preços, comissão nem desconto.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _feeType,
                  decoration: const InputDecoration(
                    labelText: 'Tipo de comissão KupON',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'percentage',
                      child: Text('Percentual (%)'),
                    ),
                    DropdownMenuItem(
                      value: 'fixed_kz',
                      child: Text('Valor fixo (Kz)'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _feeType = value);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _feeValueCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: _feeType == 'percentage'
                        ? 'Comissão (%)'
                        : 'Comissão fixa (Kz)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _discountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Desconto Carteira KupON (%)',
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _savingSettings ? null : _savePricingSettings,
                    child: _savingSettings
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Guardar configurações'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _savePricingSettings() async {
    final feeValue = num.tryParse(
      _feeValueCtrl.text.trim().replaceAll(',', '.'),
    );
    final discount = num.tryParse(
      _discountCtrl.text.trim().replaceAll(',', '.'),
    );
    if (feeValue == null || discount == null) {
      _snack('Introduza valores numéricos válidos.', error: true);
      return;
    }
    if (feeValue < 0 || (_feeType == 'percentage' && feeValue > 100)) {
      _snack('Comissão inválida (0–100% ou valor fixo ≥ 0).', error: true);
      return;
    }
    if (discount < 0 || discount > 100) {
      _snack('Desconto deve estar entre 0% e 100%.', error: true);
      return;
    }
    setState(() => _savingSettings = true);
    try {
      await _repo.savePricingSettings(
        feeType: _feeType,
        feeValue: feeValue,
        walletDiscountPct: discount,
      );
      await _loadAll();
      _snack('Configurações de preço guardadas.');
    } catch (e) {
      _snack('Não foi possível guardar: $e', error: true);
    } finally {
      if (mounted) setState(() => _savingSettings = false);
    }
  }

  // ------------------------------------------------------------ Inscrições
  Widget _buildEnrollmentsTab() {
    if (_enrollments.isEmpty) {
      return const Center(child: Text('Sem inscrições registadas.'));
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        itemCount: _enrollments.length,
        itemBuilder: (context, index) => _enrollmentCard(_enrollments[index]),
      ),
    );
  }

  Widget _enrollmentCard(Map<String, dynamic> e) {
    final route = e['contract_routes'] is Map
        ? Map<String, dynamic>.from(e['contract_routes'] as Map)
        : <String, dynamic>{};
    final status = e['status']?.toString() ?? '';
    final eligibleRefund = _canRefund(e);
    final pendingAgent = status == 'pending_agent';
    final canReplaceDriver =
        status == 'active' || status == 'pending_agent';
    final discount = (e['discount_kz'] as num?)?.toInt() ?? 0;
    final gross = (e['gross_amount_kz'] as num?)?.toInt() ?? 0;
    final paid = gross - discount;
    final refunded = (e['refunded_total_kz'] as num?)?.toInt() ?? 0;
    final paidAt = e['paid_at']?.toString();
    final payRef = e['payment_reference']?.toString();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${route['origin_name'] ?? 'Origem'} → ${route['destination_name'] ?? 'Destino'}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _statusColor(status).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _statusLabel(status),
                    style: TextStyle(
                      color: _statusColor(status),
                      fontWeight: FontWeight.w800,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${route['province'] ?? ''} • ${e['service_start_date']} — ${e['service_end_date']} • ${e['payment_method'] == 'wallet' ? 'Carteira' : 'Agente'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Passageiro: ${_shortId(e['passenger_id']?.toString())} • Motorista: ${_driverLabel(e['driver_id']?.toString())}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            Text(
              'Bruto ${_money(gross)} • Desconto ${_money(discount)} • Pago ${_money(paid)} • Reembolsado ${_money(refunded)}',
            ),
            const SizedBox(height: 4),
            Text(
              'Pagamento: ${paidAt == null ? 'NÃO CONFIRMADO' : '$paidAt (ref: ${payRef ?? '—'})'}',
              style: TextStyle(
                fontSize: 12,
                color: paidAt == null ? Colors.orange : Colors.white70,
              ),
            ),
            if (pendingAgent) ...[
              const SizedBox(height: 4),
              Text(
                'Reserva: ${e['agent_reservation_code'] ?? '—'} • Expira: ${e['agent_expires_at'] ?? '—'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (pendingAgent)
                  FilledButton.icon(
                    onPressed: () => _confirmAgentPayment(e),
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                    label: const Text('Confirmar pagamento'),
                  ),
                if (eligibleRefund)
                  OutlinedButton.icon(
                    onPressed: () => _refundDialog(e),
                    icon: const Icon(Icons.currency_exchange, size: 18),
                    label: const Text('Reembolsar'),
                  )
                else if (!pendingAgent)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      'Sem reembolso elegível',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                if (canReplaceDriver)
                  TextButton.icon(
                    onPressed: () => _replaceDriverDialog(e),
                    icon: const Icon(Icons.swap_horiz, size: 18),
                    label: const Text('Substituir motorista'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _shortId(String? value) {
    if (value == null || value.isEmpty) return '—';
    return value.length <= 8 ? value : '${value.substring(0, 8)}…';
  }

  Future<void> _confirmAgentPayment(Map<String, dynamic> e) async {
    final refCtrl = TextEditingController();
    String? error;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Confirmar pagamento do agente'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Reserva ${e['agent_reservation_code'] ?? ''} • ${_money((e['gross_amount_kz'] as num?)?.toInt() ?? 0)}',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: refCtrl,
                decoration: const InputDecoration(
                  labelText: 'Referência / comprovativo',
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () async {
                final ref = refCtrl.text.trim();
                if (ref.isEmpty) {
                  setDialogState(
                    () => error = 'A referência do pagamento é obrigatória.',
                  );
                  return;
                }
                try {
                  await _repo.confirmAgentPayment(
                    enrollmentId: e['id'].toString(),
                    paymentReference: ref,
                  );
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, true);
                  }
                } catch (err) {
                  setDialogState(
                    () => error = 'Não foi possível confirmar: $err',
                  );
                }
              },
              child: const Text('Confirmar'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await _loadAll();
      _snack('Pagamento confirmado e inscrição activada.');
    }
  }

  Future<void> _refundDialog(Map<String, dynamic> e) async {
    final paid =
        ((e['gross_amount_kz'] as num?)?.toInt() ?? 0) -
        ((e['discount_kz'] as num?)?.toInt() ?? 0);
    final remaining = paid - ((e['refunded_total_kz'] as num?)?.toInt() ?? 0);
    final amountCtrl = TextEditingController(text: '$remaining');
    final refCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    var method = 'wallet_credit';
    String? error;
    final done = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Reembolsar inscrição paga'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pago: ${_money(paid)} • Já reembolsado: ${_money(paid - remaining)} • Disponível: ${_money(remaining)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Valor (Kz)'),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Crédito na carteira'),
                        selected: method == 'wallet_credit',
                        onSelected: (_) => setDialogState(
                          () => method = 'wallet_credit',
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('Pagamento externo'),
                        selected: method == 'external_manual',
                        onSelected: (_) => setDialogState(
                          () => method = 'external_manual',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Justificação (auditada)',
                    ),
                  ),
                  if (method == 'external_manual') ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: refCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Referência do reembolso externo',
                      ),
                    ),
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(error!, style: const TextStyle(color: Colors.red)),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () async {
                final amount = int.tryParse(amountCtrl.text.trim());
                final reason = reasonCtrl.text.trim();
                final ref = refCtrl.text.trim();
                if (amount == null || amount <= 0 || amount > remaining) {
                  setDialogState(
                    () => error = 'Valor inválido para o saldo reembolsável.',
                  );
                  return;
                }
                if (reason.isEmpty) {
                  setDialogState(
                    () => error = 'A justificação é obrigatória.',
                  );
                  return;
                }
                if (method == 'external_manual' && ref.isEmpty) {
                  setDialogState(
                    () => error = 'A referência externa é obrigatória.',
                  );
                  return;
                }
                try {
                  await _repo.refundEnrollment(
                    enrollmentId: e['id'].toString(),
                    amountKz: amount,
                    method: method,
                    reason: reason,
                    paymentReference: ref.isEmpty ? null : ref,
                  );
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, true);
                  }
                } catch (err) {
                  setDialogState(
                    () => error = 'Reembolso recusado: $err',
                  );
                }
              },
              child: const Text('Confirmar reembolso'),
            ),
          ],
        ),
      ),
    );
    if (done == true) {
      await _loadAll();
      _snack('Reembolso registado.');
    }
  }

  Future<void> _replaceDriverDialog(Map<String, dynamic> e) async {
    await _driverPickerDialog(
      title: 'Substituir motorista',
      onConfirm: (driverId, reason) => _repo.replaceDriver(
        enrollmentId: e['id'].toString(),
        driverId: driverId,
        reason: reason,
      ),
      successMessage: 'Motorista substituído.',
    );
  }

  Future<void> _driverPickerDialog({
    required String title,
    required Future<Map<String, dynamic>> Function(String driverId, String reason)
    onConfirm,
    required String successMessage,
  }) async {
    if (_drivers.isEmpty) {
      _snack('Não existem motoristas registados.', error: true);
      return;
    }
    String? driverId;
    final reasonCtrl = TextEditingController();
    String? error;
    final done = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: driverId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Motorista'),
                    items: _drivers.map((d) {
                      final id = d['id'].toString();
                      return DropdownMenuItem(
                        value: id,
                        child: Text(
                          _driverLabel(id),
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (value) => setDialogState(() => driverId = value),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Justificação (auditada)',
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(error!, style: const TextStyle(color: Colors.red)),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () async {
                final reason = reasonCtrl.text.trim();
                if (driverId == null) {
                  setDialogState(
                    () => error = 'Seleccione um motorista.',
                  );
                  return;
                }
                if (reason.isEmpty) {
                  setDialogState(
                    () => error = 'A justificação é obrigatória.',
                  );
                  return;
                }
                try {
                  await onConfirm(driverId!, reason);
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, true);
                  }
                } catch (err) {
                  setDialogState(
                    () => error = 'Operação recusada: $err',
                  );
                }
              },
              child: const Text('Confirmar'),
            ),
          ],
        ),
      ),
    );
    if (done == true) {
      await _loadAll();
      _snack(successMessage);
    }
  }

  // ---------------------------------------------------------------- Saídas
  Widget _buildRunsTab() {
    if (_runs.isEmpty) {
      return const Center(child: Text('Sem saídas registadas.'));
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        itemCount: _runs.length,
        itemBuilder: (context, index) => _runCard(_runs[index]),
      ),
    );
  }

  Widget _runCard(Map<String, dynamic> run) {
    final route = run['contract_routes'] is Map
        ? Map<String, dynamic>.from(run['contract_routes'] as Map)
        : <String, dynamic>{};
    final runId = run['id']?.toString();
    final related = _enrollments
        .where((e) => e['run_id']?.toString() == runId)
        .toList();
    final active = related.where((e) => e['status'] == 'active').toList();
    final occupied = related
        .where(
          (e) =>
              e['status'] == 'active' || e['status'] == 'pending_agent',
        )
        .toList();
    final maxSeats = (run['max_seats'] as num?)?.toInt() ?? 0;
    final required = (run['quorum_required'] as num?)?.toInt() ?? 0;
    final status = run['status']?.toString() ?? '';
    final closed = status == 'cancelled' || status == 'completed';
    final drivers = active
        .map((e) => _driverLabel(e['driver_id']?.toString()))
        .toSet()
        .join(', ');
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${route['origin_name'] ?? 'Origem'} → ${route['destination_name'] ?? 'Destino'}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: (status == 'cancelled'
                            ? Colors.red
                            : status == 'quorum_met'
                            ? Colors.green
                            : status == 'completed'
                            ? Colors.blue
                            : Colors.orange)
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    status.toUpperCase(),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${run['service_start_date']} — ${run['service_end_date']} • ${route['province'] ?? ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Lugares: ${occupied.length}/$maxSeats • Quórum: ${active.length}/$required',
            ),
            const SizedBox(height: 4),
            Text(
              'Motorista(s): ${drivers.isEmpty ? 'Sem atribuição' : drivers}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (!closed) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  onPressed: () => _driverPickerDialog(
                    title: 'Atribuir motorista à saída',
                    onConfirm: (driverId, reason) => _repo.assignDriverToRun(
                      runId: runId!,
                      driverId: driverId,
                      reason: reason,
                    ),
                    successMessage:
                        'Motorista atribuído à saída e inscrições actualizadas.',
                  ),
                  icon: const Icon(Icons.assignment_ind_outlined, size: 18),
                  label: const Text('Atribuir motorista à saída'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
