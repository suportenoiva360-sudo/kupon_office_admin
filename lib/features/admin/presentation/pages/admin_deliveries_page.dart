import 'dart:async';

import 'package:google_fonts/google_fonts.dart';
import 'package:kupon_office_admin/app/theme/app_theme.dart';
import 'package:kupon_office_admin/app/widgets/admin_entrance.dart';
import 'package:kupon_office_admin/app/widgets/kupon_loader.dart';
import 'package:kupon_office_admin/core/widgets/app_snackbar.dart';
import 'package:kupon_office_admin/repositories/delivery_admin_repository.dart';
import 'package:kupon_office_admin/features/admin/presentation/widgets/admin_province_filter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Painel administrativo do sistema de Delivery.
///
/// Permite acompanhar todos os pedidos em tempo real, consultar métricas,
/// cancelar entregas elegíveis e actualizar os tarifários. As permissões e os
/// cálculos financeiros são sempre validados no servidor.
class AdminDeliveriesPage extends StatefulWidget {
  const AdminDeliveriesPage({super.key});

  @override
  State<AdminDeliveriesPage> createState() => _AdminDeliveriesPageState();
}

class _AdminDeliveriesPageState extends State<AdminDeliveriesPage>
    with SingleTickerProviderStateMixin {
  static const Color _ok = Color(0xFF3DDC97);
  static const Color _warn = Color(0xFFFFB020);
  static const Color _info = Color(0xFF6CB6FF);
  static const Color _danger = Color(0xFFFF6B6B);

  final _repo = DeliveryAdminRepository.instance;
  final _searchCtrl = TextEditingController();
  late final TabController _tabController;

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _deliveries = [];
  Map<String, dynamic> _metrics = const {};
  List<Map<String, dynamic>> _tariffs = [];
  String _statusFilter = 'all';
  String? _provinceFilter;
  String? _busyId;
  int _paintedTab = 0;

  RealtimeChannel? _channel;
  Timer? _reloadDebounce;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (!mounted || _tabController.index == _paintedTab) return;
      setState(() => _paintedTab = _tabController.index);
    });
    _searchCtrl.addListener(_onSearchChanged);
    _listenRealtime();
    _loadAll();
  }

  @override
  void dispose() {
    _reloadDebounce?.cancel();
    _channel?.unsubscribe();
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (mounted) setState(() {});
  }

  void _listenRealtime() {
    _channel = Supabase.instance.client
        .channel('admin-deliveries-feed')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'delivery_requests',
          callback: (_) => _scheduleReload(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'delivery_tariffs',
          callback: (_) => _scheduleReload(),
        )
        .subscribe();
  }

  void _scheduleReload() {
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(const Duration(milliseconds: 600), () {
      if (mounted) _loadAll(silent: true);
    });
  }

  Future<void> _loadAll({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait([
        _repo.getMetrics(),
        _repo.listDeliveries(limit: 300),
        _repo.getTariffs(),
      ]);
      if (!mounted) return;
      setState(() {
        _metrics = results[0] as Map<String, dynamic>;
        _deliveries = results[1] as List<Map<String, dynamic>>;
        _tariffs = results[2] as List<Map<String, dynamic>>;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _friendlyError(e);
      });
      if (silent) {
        showAdminSnackBar(
          context,
          message: 'Não foi possível actualizar as entregas.',
          type: AdminSnackType.error,
        );
      }
    }
  }

  String _friendlyError(Object e) {
    final raw = e.toString();
    final match = RegExp(r'message:\s*([^\n]+)').firstMatch(raw);
    final msg = match?.group(1)?.trim();
    if (msg != null && msg.isNotEmpty) return msg;
    return raw.replaceFirst('Exception: ', '');
  }

  List<Map<String, dynamic>> get _filteredDeliveries {
    final query = _searchCtrl.text.trim().toLowerCase();
    return _deliveries.where((d) {
      final status = d['status']?.toString() ?? '';
      if (_statusFilter != 'all' && status != _statusFilter) return false;
      if (_provinceFilter != null &&
          d['province_id'] != _provinceFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      final passenger = _mapOf(d['passenger']);
      final driver = _mapOf(d['driver']);
      final haystack = [
        d['id'],
        d['pickup_name'],
        d['destination_name'],
        d['recipient_name'],
        d['package_description'],
        passenger?['name'],
        passenger?['phone'],
        driver?['name'],
        driver?['phone'],
      ].whereType<Object>().join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  Map<String, dynamic>? _mapOf(dynamic value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: AdminEntrance(
        key: const ValueKey('admin_deliveries_page_entrance'),
        duration: const Duration(milliseconds: 320),
        offsetY: 12,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _pageHeader(),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _pageHeader() {
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: _loading ? null : () => _loadAll(),
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Actualizar'),
        ),
      ],
    );
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: Color(0x14FFFFFF))),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final title = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'DELIVERY',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: AppTheme.primaryContainer,
                        letterSpacing: 1.4,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Entregas',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Pedidos em tempo real, métricas e tarifários por tamanho.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                );
                if (constraints.maxWidth < 720) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [title, const SizedBox(height: 14), actions],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: title),
                    const SizedBox(width: 16),
                    Flexible(child: actions),
                  ],
                );
              },
            ),
            const SizedBox(height: 18),
            _sectionNav(),
          ],
        ),
      ),
    );
  }

  Widget _sectionNav() {
    final items = [
      (Icons.local_shipping_rounded, 'Pedidos', '${_deliveries.length}'),
      (Icons.tune_rounded, 'Tarifas', '${_tariffs.length}'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            _navChip(
              index: i,
              icon: items[i].$1,
              label: items[i].$2,
              count: items[i].$3,
            ),
          ],
        ],
      ),
    );
  }

  Widget _navChip({
    required int index,
    required IconData icon,
    required String label,
    required String count,
  }) {
    final selected = _paintedTab == index;
    return Material(
      color: selected
          ? AppTheme.primaryContainer.withValues(alpha: .14)
          : AppTheme.surfaceContainer,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _tabController.animateTo(index),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? AppTheme.primaryContainer.withValues(alpha: .7)
                  : const Color(0x14FFFFFF),
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: selected
                    ? AppTheme.primaryContainer
                    : AppTheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: GoogleFonts.spaceGrotesk(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: selected
                      ? AppTheme.onSurface
                      : AppTheme.onSurfaceVariant,
                ),
              ),
              if (count.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppTheme.primaryContainer
                        : AppTheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    count,
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: selected ? Colors.black : AppTheme.onSurface,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading && _deliveries.isEmpty && _tariffs.isEmpty) {
      return const Center(child: KuponLoader(size: 72));
    }
    if (_error != null && _deliveries.isEmpty && _tariffs.isEmpty) {
      return _errorState();
    }
    return TabBarView(
      controller: _tabController,
      children: [_buildOrdersTab(), _buildTariffsTab()],
    );
  }

  Widget _errorState() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.outlineVariant),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_rounded, color: _danger, size: 28),
                const SizedBox(height: 12),
                Text(
                  'Não foi possível carregar as entregas',
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _loadAll,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _refreshShell({required List<Widget> children}) {
    return RefreshIndicator(
      color: AppTheme.primaryContainer,
      onRefresh: () => _loadAll(silent: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 48),
        children: children,
      ),
    );
  }

  // ── Pedidos ──────────────────────────────────────────────────────────────

  Widget _buildOrdersTab() {
    final filtered = _filteredDeliveries;
    return _refreshShell(
      children: [
        _metricsGrid(),
        const SizedBox(height: 18),
        _searchField(),
        const SizedBox(height: 10),
        AdminProvinceFilter(
          width: 260,
          value: _provinceFilter,
          onChanged: (id, _) => setState(() => _provinceFilter = id),
        ),
        const SizedBox(height: 12),
        _statusFilters(),
        const SizedBox(height: 14),
        if (_deliveries.isEmpty)
          _emptyState(
            icon: Icons.local_shipping_outlined,
            text: 'Nenhuma entrega registada ainda.',
          )
        else if (filtered.isEmpty)
          _emptyState(
            icon: Icons.search_off_rounded,
            text: 'Nada corresponde aos filtros aplicados.',
          )
        else
          for (final d in filtered)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _orderCard(d),
            ),
      ],
    );
  }

  Widget _metricsGrid() {
    final total = (_metrics['total'] as num?)?.toInt() ?? 0;
    final active = (_metrics['active'] as num?)?.toInt() ?? 0;
    final delivered = (_metrics['delivered'] as num?)?.toInt() ?? 0;
    final cancelled = (_metrics['cancelled'] as num?)?.toInt() ?? 0;
    final gross = (_metrics['gross_fare_delivered'] as num?)?.toInt() ?? 0;
    final commission =
        (_metrics['commission_delivered'] as num?)?.toInt() ?? 0;
    final today = (_metrics['delivered_today'] as num?)?.toInt() ?? 0;
    final creditsOrders =
        (_metrics['credits_orders'] as num?)?.toInt() ?? 0;
    final cashOrders = (_metrics['cash_orders'] as num?)?.toInt() ?? 0;

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _metricCard(
          icon: Icons.inventory_2_outlined,
          label: 'Total',
          value: '$total',
          color: _info,
        ),
        _metricCard(
          icon: Icons.local_shipping_rounded,
          label: 'Em curso',
          value: '$active',
          color: _warn,
        ),
        _metricCard(
          icon: Icons.check_circle_rounded,
          label: 'Entregues',
          value: '$delivered',
          color: _ok,
        ),
        _metricCard(
          icon: Icons.cancel_rounded,
          label: 'Canceladas',
          value: '$cancelled',
          color: _danger,
        ),
        _metricCard(
          icon: Icons.payments_rounded,
          label: 'Receita entregue',
          value: _money(gross),
          color: AppTheme.primaryContainer,
        ),
        _metricCard(
          icon: Icons.percent_rounded,
          label: 'Comissão',
          value: _money(commission),
          color: AppTheme.primaryContainer,
        ),
        _metricCard(
          icon: Icons.today_rounded,
          label: 'Hoje',
          value: '$today',
          color: _ok,
        ),
        _metricCard(
          icon: Icons.account_balance_wallet_outlined,
          label: 'Carteira / Dinheiro',
          value: '$creditsOrders / $cashOrders',
          color: _info,
        ),
      ],
    );
  }

  Widget _metricCard({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      width: 176,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 11,
              color: AppTheme.onSurfaceVariant.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchField() {
    return TextField(
      controller: _searchCtrl,
      style: GoogleFonts.spaceGrotesk(fontSize: 13, color: AppTheme.onSurface),
      decoration: InputDecoration(
        hintText:
            'Pesquisar por id, passageiro, estafeta, local ou destinatário',
        hintStyle: GoogleFonts.spaceGrotesk(
          fontSize: 12,
          color: AppTheme.onSurfaceVariant.withValues(alpha: 0.5),
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          size: 20,
          color: AppTheme.onSurfaceVariant,
        ),
        suffixIcon: _searchCtrl.text.isEmpty
            ? null
            : IconButton(
                onPressed: () => _searchCtrl.clear(),
                icon: const Icon(Icons.close_rounded, size: 18),
                color: AppTheme.onSurfaceVariant,
              ),
        filled: true,
        fillColor: AppTheme.inputBackground,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: AppTheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: AppTheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppTheme.primaryContainer),
        ),
      ),
    );
  }

  Widget _statusFilters() {
    const filters = [
      ('all', 'Todas'),
      ('pending', 'Pendentes'),
      ('accepted', 'Aceites'),
      ('picked_up', 'Recolhidas'),
      ('delivered', 'Entregues'),
      ('cancelled', 'Canceladas'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (value, label) in filters)
          GestureDetector(
            onTap: () => setState(() => _statusFilter = value),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: _statusFilter == value
                    ? AppTheme.primaryContainer.withValues(alpha: 0.18)
                    : AppTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(100),
                border: Border.all(
                  color: _statusFilter == value
                      ? AppTheme.primaryContainer
                      : AppTheme.outlineVariant,
                ),
              ),
              child: Text(
                label,
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _statusFilter == value
                      ? AppTheme.primaryContainer
                      : AppTheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _orderCard(Map<String, dynamic> d) {
    final id = d['id']?.toString() ?? '';
    final status = d['status']?.toString() ?? '';
    final statusColor = _statusColor(status);
    final fare = (d['fare'] as num?)?.toInt() ?? 0;
    final passenger = _mapOf(d['passenger']);
    final driver = _mapOf(d['driver']);
    final busy = _busyId == id;

    return Material(
      color: AppTheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : () => _showOrderDetails(d),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.outlineVariant),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.local_shipping_rounded,
                  color: statusColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          id.length >= 8 ? '#${id.substring(0, 8)}' : '#$id',
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.onSurface,
                          ),
                        ),
                        _chip(_statusLabel(status), statusColor),
                        _chip(
                          _paymentLabel(d['payment_method']?.toString()),
                          _info,
                        ),
                        Text(
                          _sizeLabel(d['package_size']?.toString()),
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 10,
                            color: AppTheme.onSurfaceVariant.withValues(
                              alpha: 0.7,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${d['pickup_name'] ?? '–'} → ${d['destination_name'] ?? '–'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 11,
                        color: AppTheme.onSurfaceVariant.withValues(alpha: 0.75),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        'Passageiro: ${passenger?['name'] ?? '–'}',
                        'Estafeta: ${driver?['name'] ?? 'Sem estafeta'}',
                      ].join('  •  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 10,
                        color: AppTheme.onSurfaceVariant.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _fmtDate(d['created_at']),
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 10,
                      color: AppTheme.onSurfaceVariant.withValues(alpha: 0.55),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _money(fare),
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryContainer,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 8),
              if (busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppTheme.onSurfaceVariant.withValues(alpha: 0.5),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showOrderDetails(Map<String, dynamic> d) async {
    final id = d['id']?.toString() ?? '';
    final status = d['status']?.toString() ?? '';
    final canCancel = status == 'pending' || status == 'accepted';
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final passenger = _mapOf(d['passenger']);
        final driver = _mapOf(d['driver']);
        final fare = (d['fare'] as num?)?.toInt() ?? 0;
        final commission = (d['commission'] as num?)?.toInt() ?? 0;
        final pickupLat = d['pickup_lat'];
        final pickupLng = d['pickup_lng'];
        final destLat = d['destination_lat'];
        final destLng = d['destination_lng'];
        return Dialog(
          backgroundColor: AppTheme.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppTheme.outlineVariant),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 640,
              maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.88,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              id.length >= 8
                                  ? 'Entrega #${id.substring(0, 8)}'
                                  : 'Entrega #$id',
                              style: GoogleFonts.spaceGrotesk(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                _chip(
                                  _statusLabel(status),
                                  _statusColor(status),
                                ),
                                const SizedBox(width: 6),
                                _chip(
                                  _paymentLabel(
                                    d['payment_method']?.toString(),
                                  ),
                                  _info,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            _money(fare),
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryContainer,
                            ),
                          ),
                          Text(
                            _fmtDate(d['created_at']),
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 10,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        icon: const Icon(Icons.close_rounded, size: 20),
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0x1FFFFFFF)),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _detailSection('Participantes', [
                          _infoRow(
                            Icons.person_rounded,
                            'Passageiro',
                            '${passenger?['name'] ?? '–'}${_phoneSuffix(passenger?['phone'])}',
                          ),
                          _infoRow(
                            Icons.two_wheeler_rounded,
                            'Estafeta',
                            driver == null
                                ? 'Sem estafeta'
                                : '${driver['name'] ?? '–'}${_phoneSuffix(driver['phone'])}',
                          ),
                          if (driver != null &&
                              [
                                driver['vehicle_model'],
                                driver['vehicle_color'],
                                driver['vehicle_plate'],
                              ].any(
                                (v) => v != null && v.toString().isNotEmpty,
                              ))
                            _infoRow(
                              Icons.pedal_bike_rounded,
                              'Veículo',
                              [
                                driver['vehicle_model'],
                                driver['vehicle_color'],
                                driver['vehicle_plate'],
                              ]
                                  .where(
                                    (v) =>
                                        v != null && v.toString().isNotEmpty,
                                  )
                                  .join(' · '),
                            ),
                        ]),
                        const SizedBox(height: 12),
                        _detailSection('Rota', [
                          _infoRow(
                            Icons.my_location_rounded,
                            'Recolha',
                            '${d['pickup_name'] ?? '–'}'
                                '${_coordsSuffix(pickupLat, pickupLng)}',
                          ),
                          _infoRow(
                            Icons.location_on_rounded,
                            'Destino',
                            '${d['destination_name'] ?? '–'}'
                                '${_coordsSuffix(destLat, destLng)}',
                          ),
                          _infoRow(
                            Icons.route_rounded,
                            'Distância / duração',
                            '${_numFmt(d['distance'])} km · ${d['duration'] ?? '–'} min',
                          ),
                        ]),
                        const SizedBox(height: 12),
                        _detailSection('Encomenda', [
                          _infoRow(
                            Icons.straighten_rounded,
                            'Tamanho',
                            _sizeLabel(d['package_size']?.toString()),
                          ),
                          _infoRow(
                            Icons.description_rounded,
                            'Descrição',
                            '${d['package_description'] ?? '–'}',
                          ),
                          _infoRow(
                            Icons.person_pin_circle_rounded,
                            'Destinatário',
                            '${d['recipient_name'] ?? '–'}${_phoneSuffix(d['recipient_phone'])}',
                          ),
                          if ((d['notes']?.toString() ?? '').isNotEmpty)
                            _infoRow(
                              Icons.sticky_note_2_rounded,
                              'Notas',
                              d['notes'].toString(),
                            ),
                        ]),
                        const SizedBox(height: 12),
                        _detailSection('Pagamento e estado', [
                          _infoRow(
                            Icons.payments_rounded,
                            'Método',
                            _paymentLabel(d['payment_method']?.toString()),
                          ),
                          _infoRow(
                            Icons.percent_rounded,
                            'Comissão KupON',
                            _money(commission),
                          ),
                          _infoRow(
                            Icons.calculate_rounded,
                            'Ganho do estafeta',
                            _money(
                              ((d['fare'] as num?)?.toInt() ?? 0) - commission,
                            ),
                          ),
                          _infoRow(
                            Icons.account_balance_wallet_rounded,
                            'Liquidado ao estafeta',
                            d['driver_settled'] == true ? 'Sim' : 'Não',
                          ),
                          _infoRow(
                            Icons.schedule_rounded,
                            'Aceite em',
                            d['accepted_at'] == null
                                ? '–'
                                : _fmtDate(d['accepted_at']),
                          ),
                          _infoRow(
                            Icons.inventory_rounded,
                            'Recolhida em',
                            d['picked_up_at'] == null
                                ? '–'
                                : _fmtDate(d['picked_up_at']),
                          ),
                          _infoRow(
                            Icons.check_circle_rounded,
                            'Entregue em',
                            d['delivered_at'] == null
                                ? '–'
                                : _fmtDate(d['delivered_at']),
                          ),
                          if (d['cancelled_at'] != null)
                            _infoRow(
                              Icons.cancel_rounded,
                              'Cancelada em',
                              '${_fmtDate(d['cancelled_at'])}'
                                  '${(d['cancel_reason']?.toString() ?? '').isNotEmpty ? ' · ${d['cancel_reason']}' : ''}',
                            ),
                        ]),
                      ],
                    ),
                  ),
                ),
                if (canCancel) ...[
                  const Divider(height: 1, color: Color(0x1FFFFFFF)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            Navigator.pop(dialogContext, 'cancel'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _danger,
                          side: const BorderSide(color: _danger),
                        ),
                        icon: const Icon(Icons.cancel_rounded, size: 18),
                        label: const Text('Cancelar entrega'),
                      ),
                    ),
                  ),
                ] else
                  const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
    if (action != 'cancel' || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancelar entrega?'),
        content: const Text(
          'A entrega será cancelada pelo administrador. Se paga pela carteira '
          'KupON, o valor é reembolsado integralmente ao passageiro.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Voltar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.errorContainer,
              foregroundColor: AppTheme.onErrorContainer,
              minimumSize: const Size(0, 42),
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Cancelar entrega'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _cancelDelivery(id);
  }

  String _phoneSuffix(dynamic phone) {
    final value = phone?.toString().trim() ?? '';
    return value.isEmpty ? '' : ' · $value';
  }

  String _coordsSuffix(dynamic lat, dynamic lng) {
    if (lat == null || lng == null) return '';
    final la = double.tryParse(lat.toString());
    final ln = double.tryParse(lng.toString());
    if (la == null || ln == null) return '';
    return ' (${la.toStringAsFixed(5)}, ${ln.toStringAsFixed(5)})';
  }

  Future<void> _cancelDelivery(String id) async {
    setState(() => _busyId = id);
    try {
      await _repo.cancelDelivery(id, reason: 'Cancelada pelo administrador');
      if (!mounted) return;
      showAdminSnackBar(
        context,
        message: 'Entrega cancelada pelo administrador.',
        type: AdminSnackType.success,
      );
      await _loadAll(silent: true);
    } catch (e) {
      if (!mounted) return;
      showAdminSnackBar(
        context,
        message: _friendlyError(e),
        type: AdminSnackType.error,
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Widget _detailSection(String title, List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppTheme.onSurfaceVariant,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 15, color: AppTheme.onSurfaceVariant),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 11,
                color: AppTheme.onSurfaceVariant.withValues(alpha: 0.75),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Tarifas ──────────────────────────────────────────────────────────────

  Widget _buildTariffsTab() {
    return _refreshShell(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.primaryContainer.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppTheme.primaryContainer.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: AppTheme.primaryContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Os preços são calculados no servidor a partir destes '
                  'tarifários e do factor regional da província. A comissão é '
                  'congelada no momento em que o estafeta aceita a entrega.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_tariffs.isEmpty)
          _emptyState(
            icon: Icons.tune_rounded,
            text: 'Sem tarifários configurados.',
          )
        else
          for (final t in _tariffs)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _tariffCard(t),
            ),
      ],
    );
  }

  Widget _tariffCard(Map<String, dynamic> t) {
    final size = t['size']?.toString() ?? '';
    final active = t['is_active'] == true;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppTheme.primaryContainer.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  size == 'small'
                      ? Icons.description_rounded
                      : size == 'medium'
                      ? Icons.inventory_2_rounded
                      : Icons.archive_rounded,
                  size: 20,
                  color: AppTheme.primaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _sizeLabel(size),
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.onSurface,
                      ),
                    ),
                    Text(
                      _sizeDescription(size),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 11,
                        color: AppTheme.onSurfaceVariant.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              _chip(active ? 'Activo' : 'Inactivo', active ? _ok : _danger),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: () => _editTariff(t),
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: const Text('Editar'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _tariffPill(
                'Base',
                _money((t['base_fare'] as num?)?.toInt() ?? 0),
              ),
              _tariffPill('Por km', _money((t['per_km'] as num?)?.toInt() ?? 0)),
              _tariffPill(
                'Por min',
                _money((t['per_minute'] as num?)?.toInt() ?? 0),
              ),
              _tariffPill(
                'Mínimo',
                _money((t['minimum_fare'] as num?)?.toInt() ?? 0),
              ),
              _tariffPill(
                'Comissão',
                '${(t['commission_percentage'] as num?)?.toInt() ?? 0}%',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tariffPill(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Text(
        '$label: $value',
        style: GoogleFonts.spaceGrotesk(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppTheme.onSurface,
        ),
      ),
    );
  }

  Future<void> _editTariff(Map<String, dynamic> tariff) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _TariffEditDialog(tariff: tariff),
    );
    if (saved == true && mounted) {
      showAdminSnackBar(
        context,
        message: 'Tarifa actualizada com sucesso.',
        type: AdminSnackType.success,
      );
      await _loadAll(silent: true);
    }
  }

  // ── Formatação / etiquetas ───────────────────────────────────────────────

  Widget _emptyState({required IconData icon, required String text}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(icon, size: 44, color: AppTheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 13,
              color: AppTheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(
        label,
        style: GoogleFonts.spaceGrotesk(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: color,
        ),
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

  String _numFmt(dynamic value) {
    final n = double.tryParse(value?.toString() ?? '');
    if (n == null) return '–';
    return n.toStringAsFixed(1);
  }

  String _fmtDate(dynamic raw) {
    final dt = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    if (dt == null) return '–';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)}/${dt.year} ${two(dt.hour)}:${two(dt.minute)}';
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'delivered':
        return _ok;
      case 'cancelled':
        return _danger;
      case 'accepted':
        return _info;
      case 'picked_up':
        return AppTheme.primaryContainer;
      default:
        return _warn;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'accepted':
        return 'Aceite';
      case 'picked_up':
        return 'Recolhida';
      case 'delivered':
        return 'Entregue';
      case 'cancelled':
        return 'Cancelada';
      default:
        return 'Pendente';
    }
  }

  String _paymentLabel(String? method) {
    return method == 'cash' ? 'Dinheiro' : 'Carteira KupON';
  }

  String _sizeLabel(String? size) {
    switch (size) {
      case 'medium':
        return 'Média';
      case 'large':
        return 'Grande';
      default:
        return 'Pequena';
    }
  }

  String _sizeDescription(String size) {
    switch (size) {
      case 'medium':
        return 'Até 10 kg · caixa média';
      case 'large':
        return 'Até 25 kg · volumes grandes';
      default:
        return 'Documentos e pequenos volumes';
    }
  }
}

class _TariffEditDialog extends StatefulWidget {
  const _TariffEditDialog({required this.tariff});

  final Map<String, dynamic> tariff;

  @override
  State<_TariffEditDialog> createState() => _TariffEditDialogState();
}

class _TariffEditDialogState extends State<_TariffEditDialog> {
  final _repo = DeliveryAdminRepository.instance;
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _baseCtrl;
  late final TextEditingController _perKmCtrl;
  late final TextEditingController _perMinuteCtrl;
  late final TextEditingController _minimumCtrl;
  late final TextEditingController _commissionCtrl;
  late bool _isActive;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final t = widget.tariff;
    _baseCtrl = TextEditingController(
      text: '${(t['base_fare'] as num?)?.toInt() ?? 0}',
    );
    _perKmCtrl = TextEditingController(
      text: '${(t['per_km'] as num?)?.toInt() ?? 0}',
    );
    _perMinuteCtrl = TextEditingController(
      text: '${(t['per_minute'] as num?)?.toInt() ?? 0}',
    );
    _minimumCtrl = TextEditingController(
      text: '${(t['minimum_fare'] as num?)?.toInt() ?? 0}',
    );
    _commissionCtrl = TextEditingController(
      text: '${(t['commission_percentage'] as num?)?.toInt() ?? 0}',
    );
    _isActive = t['is_active'] == true;
  }

  @override
  void dispose() {
    _baseCtrl.dispose();
    _perKmCtrl.dispose();
    _perMinuteCtrl.dispose();
    _minimumCtrl.dispose();
    _commissionCtrl.dispose();
    super.dispose();
  }

  String? _validateInt(String? value, {int? min, int? max}) {
    final parsed = int.tryParse((value ?? '').trim());
    if (parsed == null) return 'Valor inválido';
    if (min != null && parsed < min) return 'Mínimo $min';
    if (max != null && parsed > max) return 'Máximo $max';
    return null;
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _repo.updateTariff(
        size: widget.tariff['size'].toString(),
        baseFare: int.parse(_baseCtrl.text.trim()),
        perKm: int.parse(_perKmCtrl.text.trim()),
        perMinute: int.parse(_perMinuteCtrl.text.trim()),
        minimumFare: int.parse(_minimumCtrl.text.trim()),
        commissionPercentage: int.parse(_commissionCtrl.text.trim()),
        isActive: _isActive,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.tariff['size']?.toString() ?? '';
    final sizeLabel = switch (size) {
      'medium' => 'Média',
      'large' => 'Grande',
      _ => 'Pequena',
    };
    return AlertDialog(
      title: Text('Editar tarifa · $sizeLabel'),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _baseCtrl,
                        keyboardType: TextInputType.number,
                        validator: (v) => _validateInt(v, min: 0),
                        decoration: const InputDecoration(
                          labelText: 'Tarifa base (Kz)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _perKmCtrl,
                        keyboardType: TextInputType.number,
                        validator: (v) => _validateInt(v, min: 0),
                        decoration: const InputDecoration(labelText: 'Por km (Kz)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _perMinuteCtrl,
                        keyboardType: TextInputType.number,
                        validator: (v) => _validateInt(v, min: 0),
                        decoration: const InputDecoration(
                          labelText: 'Por minuto (Kz)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _minimumCtrl,
                        keyboardType: TextInputType.number,
                        validator: (v) => _validateInt(v, min: 0),
                        decoration: const InputDecoration(
                          labelText: 'Mínimo (Kz)',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _commissionCtrl,
                  keyboardType: TextInputType.number,
                  validator: (v) => _validateInt(v, min: 0, max: 100),
                  decoration: const InputDecoration(
                    labelText: 'Comissão KupON (%)',
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _isActive,
                  onChanged: (v) => setState(() => _isActive = v),
                  activeThumbColor: AppTheme.primaryContainer,
                  title: const Text(
                    'Tarifa activa',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Se inactiva, deixam de ser criadas entregas deste tamanho.',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: const TextStyle(fontSize: 12, color: AppTheme.errorContainer),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 42)),
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_rounded, size: 18),
          label: Text(_saving ? 'A guardar...' : 'Guardar'),
        ),
      ],
    );
  }
}
