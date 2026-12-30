import 'package:material_ui/material_ui.dart';
import 'package:kupon_office_admin/app/theme/app_theme.dart';
import 'package:kupon_office_admin/app/widgets/kupon_loader.dart';
import 'package:kupon_office_admin/app/models/province.dart';
import 'package:kupon_office_admin/repositories/contracts_admin_repository.dart';
import 'package:kupon_office_admin/features/admin/presentation/widgets/admin_province_filter.dart';

import 'package:kupon_office_admin/app/widgets/admin_entrance.dart';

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
  final _routeSearchCtrl = TextEditingController();
  final _enrollmentSearchCtrl = TextEditingController();
  String _routeStatusFilter = 'all';
  String _enrollmentStatusFilter = 'all';
  String? _provinceFilterId;
  String? _provinceFilterName;
  String _feeType = 'percentage';
  bool _savingSettings = false;
  int _paintedTab = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (!mounted || _tabController.index == _paintedTab) return;
      setState(() => _paintedTab = _tabController.index);
    });
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _feeValueCtrl.dispose();
    _discountCtrl.dispose();
    _routeSearchCtrl.dispose();
    _enrollmentSearchCtrl.dispose();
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
    'open' => 'EM PREPARAÇÃO',
    'quorum_met' => 'QUÓRUM',
    _ => status.toUpperCase(),
  };

  static const _ok = Color(0xFF3DDC97);
  static const _warn = Color(0xFFFFB020);
  static const _info = Color(0xFF6CB6FF);
  static const _danger = Color(0xFFFF6B6B);

  Color _statusColor(String status) => switch (status) {
    'active' => _ok,
    'pending_agent' => _warn,
    'completed' => _info,
    'cancelled' || 'expired' => _danger,
    _ => AppTheme.outline,
  };

  bool _canRefund(Map<String, dynamic> e) {
    final status = e['status']?.toString() ?? '';
    if (!['active', 'cancelled', 'completed'].contains(status)) return false;
    if (e['paid_at'] == null) return false;
    final ref = e['payment_reference']?.toString().trim() ?? '';
    if (ref.isEmpty) return false;
    final paid =
        ((e['gross_amount_kz'] as num?)?.toInt() ?? 0) -
        ((e['discount_kz'] as num?)?.toInt() ?? 0);
    final refunded = (e['refunded_total_kz'] as num?)?.toInt() ?? 0;
    return paid > 0 && refunded < paid;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: AdminEntrance(
        key: ValueKey('admin_contracts_page_entrance'),
        duration: const Duration(milliseconds: 320),
        offsetY: 12,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _pageHeader(),
            Expanded(
              child: _loading
                  ? const Center(child: KuponLoader(size: 72))
                  : _error != null
                  ? _errorState()
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildRoutesTab(),
                        _buildPricingTab(),
                        _buildEnrollmentsTab(),
                        _buildRunsTab(),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pageHeader() {
    final index = _paintedTab;
    final actions = Row(
      spacing: 8,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        OutlinedButton.icon(
          onPressed: _loading ? null : _loadAll,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Actualizar'),
        ),
        if (index == 0)
          // O tema do FilledButton tem minimumSize com largura infinita;
          // dentro de um Wrap num Row sem largura máxima isso rebenta.
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => _editRouteDialog(),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Nova rota'),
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
                      'CONTRATOS',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: AppTheme.primaryContainer,
                        letterSpacing: 1.4,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Contratos de rota',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Rotas, preços, inscrições e saídas num único painel.',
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
      (Icons.alt_route_rounded, 'Rotas', '${_routes.length}'),
      (Icons.percent_rounded, 'Preços', ''),
      (Icons.receipt_long_outlined, 'Inscrições', '${_enrollments.length}'),
      (Icons.groups_outlined, 'Saídas', '${_runs.length}'),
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
                style: TextStyle(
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
                    style: TextStyle(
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

  Widget _errorState() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _panel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_rounded, color: _danger, size: 28),
                const SizedBox(height: 12),
                Text(
                  'Não foi possível carregar',
                  style: Theme.of(context).textTheme.titleMedium,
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

  Widget _pageBody({required List<Widget> children}) {
    return RefreshIndicator(
      color: AppTheme.primaryContainer,
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 48),
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- Rotas
  List<Map<String, dynamic>> get _filteredRoutes {
    final query = _routeSearchCtrl.text.trim().toLowerCase();
    return _routes.where((route) {
      final active = route['is_active'] == true;
      if (_routeStatusFilter == 'active' && !active) return false;
      if (_routeStatusFilter == 'inactive' && active) return false;
      if (_provinceFilterName != null &&
          route['province']?.toString() != _provinceFilterName) {
        return false;
      }
      if (query.isEmpty) return true;
      final searchable = [
        route['origin_name'],
        route['destination_name'],
        route['province'],
      ].join(' ').toLowerCase();
      return searchable.contains(query);
    }).toList();
  }

  Widget _buildRoutesTab() {
    final activeCount = _routes.where((r) => r['is_active'] == true).length;
    final visibleRoutes = _filteredRoutes;
    return _pageBody(
      children: [
        _buildOverviewStrip([
          _overviewMetric(
            icon: Icons.alt_route_rounded,
            label: 'Rotas totais',
            value: '${_routes.length}',
          ),
          _overviewMetric(
            icon: Icons.check_circle_outline_rounded,
            label: 'Activas',
            value: '$activeCount',
            accent: _ok,
          ),
          _overviewMetric(
            icon: Icons.pause_circle_outline_rounded,
            label: 'Inactivas',
            value: '${_routes.length - activeCount}',
            accent: _warn,
          ),
        ]),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: AdminProvinceFilter(
            value: _provinceFilterId,
            onChanged: (id, name) => setState(() {
              _provinceFilterId = id;
              _provinceFilterName = name;
            }),
          ),
        ),
        const SizedBox(height: 10),
        _toolbar(
          controller: _routeSearchCtrl,
          hint: 'Pesquisar origem, destino ou província',
          filters: [
            ('Todas', 'all'),
            ('Activas', 'active'),
            ('Inactivas', 'inactive'),
          ],
          selected: _routeStatusFilter,
          onFilter: (v) => setState(() => _routeStatusFilter = v),
          resultLabel: _routes.isEmpty
              ? null
              : '${visibleRoutes.length} de ${_routes.length}',
        ),
        const SizedBox(height: 14),
        if (_routes.isEmpty)
          _emptyState(
            icon: Icons.alt_route_rounded,
            title: 'Ainda não existem rotas',
            message: 'Crie a primeira rota para começar a receber inscrições.',
            action: FilledButton.icon(
              onPressed: () => _editRouteDialog(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Nova rota'),
            ),
          )
        else if (visibleRoutes.isEmpty)
          _emptyState(
            icon: Icons.search_off_rounded,
            title: 'Nenhuma rota encontrada',
            message: 'Altere a pesquisa ou o filtro seleccionado.',
          )
        else
          _cardGrid(visibleRoutes.map(_routeCard).toList()),
      ],
    );
  }

  Widget _routeCard(Map<String, dynamic> route) {
    final active = route['is_active'] == true;
    final departure = _timeValue(route['departure_time'], '--:--');
    final returning = _timeValue(route['return_time'], '--:--');
    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  route['province']?.toString() ?? 'Província não definida',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: AppTheme.onSurfaceVariant,
                    letterSpacing: .6,
                    fontSize: 11,
                  ),
                ),
              ),
              _statusPill(active ? 'ACTIVA' : 'INACTIVA', active ? _ok : _warn),
            ],
          ),
          const SizedBox(height: 14),
          _leg(
            time: departure,
            label: 'Ida',
            place: route['origin_name']?.toString() ?? 'Origem',
            first: true,
          ),
          _leg(
            time: returning,
            label: 'Volta',
            place: route['destination_name']?.toString() ?? 'Destino',
            first: false,
          ),
          if ((route['default_driver_id']?.toString().isNotEmpty ?? false)) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.badge_outlined,
                  size: 15,
                  color: AppTheme.onSurfaceVariant,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Motorista predefinido: ${_driverLabel(route['default_driver_id'].toString())}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ],
          if (route['stops'] is List &&
              (route['stops'] as List).isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Paragens: ${(route['stops'] as List).map((stop) => stop is Map ? stop['name'] : stop).join(' · ')}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppTheme.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0x14FFFFFF)),
          const SizedBox(height: 12),
          Row(
            children: [
              _statCell('Lugares', '${route['max_seats']}'),
              _statCell('Quórum', '${route['min_quorum_pct']}%'),
              _statCell('Duração', '${route['service_days']} d'),
              _statCell(
                'Preço base',
                _money(route['min_price_kz']),
                emphasize: true,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: () => _editRouteDialog(route: route),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Editar'),
              ),
              const Spacer(),
              Text(
                active ? 'Activa' : 'Inactiva',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(width: 4),
              Switch.adaptive(
                value: active,
                onChanged: (value) => _toggleRoute(route, value),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _leg({
    required String time,
    required String label,
    required String place,
    required bool first,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 18,
          child: Column(
            children: [
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: first ? AppTheme.primaryContainer : Colors.transparent,
                  border: Border.all(
                    color: AppTheme.primaryContainer,
                    width: 2,
                  ),
                ),
              ),
              if (first)
                Container(
                  width: 2,
                  height: 28,
                  color: AppTheme.primaryContainer.withValues(alpha: .45),
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: first ? 10 : 0),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 10,
                          letterSpacing: 1,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        place,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  time,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _statCell(String label, String value, {bool emphasize = false}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 10,
              letterSpacing: .6,
              fontWeight: FontWeight.w700,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: emphasize ? 14 : 13,
              color: emphasize ? AppTheme.primaryContainer : AppTheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusPill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: .35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: .5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _panel({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(16),
  }) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x14FFFFFF)),
      ),
      child: child,
    );
  }

  Widget _buildOverviewStrip(List<Widget> metrics) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 900
            ? metrics.length.clamp(1, 4)
            : constraints.maxWidth >= 560
            ? 2
            : 1;
        final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: metrics
              .map((metric) => SizedBox(width: width, child: metric))
              .toList(),
        );
      },
    );
  }

  Widget _cardGrid(List<Widget> cards) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 980 ? 2 : 1;
        if (columns == 1) {
          return Column(
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                cards[i],
              ],
            ],
          );
        }
        final width = (constraints.maxWidth - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: cards
              .map((card) => SizedBox(width: width, child: card))
              .toList(),
        );
      },
    );
  }

  Widget _overviewMetric({
    required IconData icon,
    required String label,
    required String value,
    Color accent = AppTheme.primaryContainer,
  }) {
    return _panel(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 10,
                    letterSpacing: .7,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolbar({
    required TextEditingController controller,
    required String hint,
    required List<(String, String)> filters,
    required String selected,
    required ValueChanged<String> onFilter,
    String? resultLabel,
  }) {
    return _panel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: controller,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: hint,
              isDense: true,
              filled: true,
              fillColor: AppTheme.surfaceContainerLowest,
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: controller.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        controller.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final filter in filters)
                      _filterChip(filter.$1, filter.$2, selected, onFilter),
                  ],
                ),
              ),
              if (resultLabel != null)
                Text(resultLabel, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ],
      ),
    );
  }

  Widget _filterChip(
    String label,
    String value,
    String selected,
    ValueChanged<String> onSelected,
  ) {
    final on = selected == value;
    return Material(
      color: on
          ? AppTheme.primaryContainer.withValues(alpha: .16)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => onSelected(value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: on ? AppTheme.primaryContainer : const Color(0x22FFFFFF),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: on ? AppTheme.primaryContainer : AppTheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String message,
    Widget? action,
  }) {
    return _panel(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: AppTheme.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (action != null) ...[const SizedBox(height: 16), action],
        ],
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

  Widget _driverSelectionField(
    String? selectedId, {
    required ValueChanged<String?> onChanged,
  }) {
    final selected = _drivers.cast<Map<String, dynamic>?>().firstWhere(
      (driver) => driver?['id']?.toString() == selectedId,
      orElse: () => null,
    );
    final user = selected?['users'];
    final userMap = user is Map ? user : const <String, dynamic>{};
    final photo = userMap['photo_url']?.toString();
    final name =
        userMap['name']?.toString() ??
        (selectedId == null
            ? 'Sem motorista definido'
            : 'Motorista ${_shortId(selectedId)}');
    final province = selected?['provinces'] is Map
        ? (selected!['provinces'] as Map)['name']?.toString() ??
              'Província não indicada'
        : 'Província não indicada';
    final rating = (selected?['rating'] as num?)?.toDouble();

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final chosen = await _showDriverPicker(selectedId);
        if (chosen != null) onChanged(chosen.isEmpty ? null : chosen);
      },
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Motorista responsável (opcional)',
          helperText: 'Motorista predefinido para novas inscrições desta rota.',
          prefixIcon: Icon(Icons.directions_car_filled_outlined),
          suffixIcon: Icon(Icons.search_rounded),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: AppTheme.surfaceContainerHighest,
              backgroundImage: photo != null && photo.isNotEmpty
                  ? NetworkImage(photo)
                  : null,
              child: photo == null || photo.isEmpty
                  ? const Icon(Icons.person_outline_rounded, size: 20)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    selectedId == null
                        ? 'Toque para pesquisar motoristas'
                        : province,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (selected != null) ...[
              const Icon(
                Icons.star_rounded,
                color: Color(0xFFFFC247),
                size: 17,
              ),
              const SizedBox(width: 3),
              Text(
                rating == null || rating <= 0
                    ? 'Novo'
                    : rating.toStringAsFixed(1),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<String?> _showDriverPicker(String? currentId) async {
    final searchCtrl = TextEditingController();
    var query = '';
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setPickerState) {
          final normalized = query.trim().toLowerCase();
          final filtered = _drivers.where((driver) {
            final user = driver['users'];
            final userMap = user is Map ? user : const <String, dynamic>{};
            final provinceData = driver['provinces'];
            final province = provinceData is Map
                ? provinceData['name']?.toString() ?? ''
                : '';
            final searchable = [
              userMap['name'],
              userMap['phone'],
              province,
              driver['category'],
              driver['id'],
            ].whereType<Object>().join(' ').toLowerCase();
            return normalized.isEmpty || searchable.contains(normalized);
          }).toList();

          return Dialog(
            backgroundColor: AppTheme.surface,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 24,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Seleccionar motorista',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Fechar',
                          onPressed: () => Navigator.pop(dialogContext),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    Text(
                      '${_drivers.length} motoristas aprovados disponíveis',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: searchCtrl,
                      autofocus: true,
                      onChanged: (value) => setPickerState(() => query = value),
                      decoration: InputDecoration(
                        hintText: 'Pesquisar por nome, telefone, província...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: query.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () {
                                  searchCtrl.clear();
                                  setPickerState(() => query = '');
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Flexible(
                      child: filtered.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(28),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.person_search_rounded,
                                      size: 38,
                                    ),
                                    const SizedBox(height: 8),
                                    const Text('Nenhum motorista encontrado'),
                                    Text(
                                      'Experimente outro nome, telefone ou província.',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final driver = filtered[index];
                                final id = driver['id'].toString();
                                final user = driver['users'];
                                final userMap = user is Map
                                    ? user
                                    : const <String, dynamic>{};
                                final provinceData = driver['provinces'];
                                final provinceName = provinceData is Map
                                    ? provinceData['name']?.toString() ??
                                          'Província não indicada'
                                    : 'Província não indicada';
                                final rating =
                                    (driver['rating'] as num?)?.toDouble() ?? 0;
                                final trips =
                                    (driver['total_trips'] as num?)?.toInt() ??
                                    0;
                                final imageUrl =
                                    userMap['photo_url']?.toString() ?? '';
                                final isOnline = driver['is_online'] == true;
                                final isSelected = id == currentId;
                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 5,
                                  ),
                                  selected: isSelected,
                                  leading: Stack(
                                    children: [
                                      CircleAvatar(
                                        radius: 24,
                                        backgroundColor:
                                            AppTheme.surfaceContainerHighest,
                                        backgroundImage: imageUrl.isNotEmpty
                                            ? NetworkImage(imageUrl)
                                            : null,
                                        child: imageUrl.isEmpty
                                            ? const Icon(
                                                Icons.person_outline_rounded,
                                              )
                                            : null,
                                      ),
                                      Positioned(
                                        right: 0,
                                        bottom: 0,
                                        child: Container(
                                          width: 11,
                                          height: 11,
                                          decoration: BoxDecoration(
                                            color: isOnline
                                                ? _ok
                                                : AppTheme.onSurfaceVariant,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: AppTheme.surface,
                                              width: 1.5,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  title: Text(
                                    userMap['name']?.toString() ?? 'Motorista',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const SizedBox(height: 3),
                                      Wrap(
                                        spacing: 10,
                                        runSpacing: 3,
                                        children: [
                                          _driverPickerMeta(
                                            Icons.location_on_outlined,
                                            provinceName,
                                          ),
                                          _driverPickerMeta(
                                            Icons.phone_outlined,
                                            userMap['phone']?.toString() ??
                                                'Sem telefone',
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 12,
                                        children: [
                                          _driverPickerMeta(
                                            Icons.star_rounded,
                                            rating > 0
                                                ? rating.toStringAsFixed(1)
                                                : 'Sem avaliação',
                                            color: const Color(0xFFFFC247),
                                          ),
                                          _driverPickerMeta(
                                            Icons.route_outlined,
                                            '$trips viagens',
                                          ),
                                          _driverPickerMeta(
                                            Icons.circle,
                                            isOnline ? 'Online' : 'Offline',
                                            color: isOnline
                                                ? _ok
                                                : AppTheme.onSurfaceVariant,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  trailing: isSelected
                                      ? const Icon(
                                          Icons.check_circle_rounded,
                                          color: _ok,
                                        )
                                      : const Icon(Icons.chevron_right_rounded),
                                  onTap: () => Navigator.pop(dialogContext, id),
                                );
                              },
                            ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        TextButton.icon(
                          onPressed: () => Navigator.pop(dialogContext, ''),
                          icon: const Icon(Icons.person_off_outlined),
                          label: const Text('Sem motorista'),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: const Text('Cancelar'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    searchCtrl.dispose();
    return result;
  }

  Widget _driverPickerMeta(IconData icon, String value, {Color? color}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color ?? AppTheme.onSurfaceVariant),
        const SizedBox(width: 3),
        Text(
          value,
          style: TextStyle(
            fontSize: 11,
            color: color ?? AppTheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Future<void> _editRouteDialog({Map<String, dynamic>? route}) async {
    final isNew = route == null;
    final originCtrl = TextEditingController(
      text: route?['origin_name']?.toString() ?? '',
    );
    final destCtrl = TextEditingController(
      text: route?['destination_name']?.toString() ?? '',
    );
    final existingStops = route?['stops'] is List
        ? (route!['stops'] as List)
              .map(
                (stop) =>
                    stop is Map ? stop['name']?.toString() : stop?.toString(),
              )
              .whereType<String>()
              .where((name) => name.trim().isNotEmpty)
              .join(', ')
        : '';
    final stopsCtrl = TextEditingController(text: existingStops);
    String selectedProvince = route?['province']?.toString() ?? 'Luanda';
    if (!kProvinces.any((p) => p.name == selectedProvince)) {
      selectedProvince = 'Luanda';
    }
    String? selectedDriverId = route?['default_driver_id']?.toString();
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
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: originCtrl,
                    decoration: const InputDecoration(labelText: 'Origem'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: destCtrl,
                    decoration: const InputDecoration(labelText: 'Destino'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: stopsCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Paragens intermédias (opcional)',
                      hintText: 'Ex.: Cacuaco, Ndalatando, Dondo',
                      prefixIcon: Icon(Icons.alt_route_outlined),
                      helperText: 'Separe cada paragem por vírgulas.',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: selectedProvince,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Província',
                      prefixIcon: Icon(Icons.location_on_outlined),
                    ),
                    items: kProvinces
                        .map(
                          (p) => DropdownMenuItem(
                            value: p.name,
                            child: Text(p.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => selectedProvince = value);
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  _driverSelectionField(
                    selectedDriverId,
                    onChanged: (value) =>
                        setDialogState(() => selectedDriverId = value),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: departureCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Ida (HH:MM)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: returnCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Volta (HH:MM)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: seatsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Lugares',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: quorumCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Quórum (%)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Preço base (Kz)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: daysCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Duração (dias)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (formError != null) ...[
                    const SizedBox(height: 10),
                    Text(formError!, style: const TextStyle(color: Colors.red)),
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
                final province = selectedProvince;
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
                  await _repo.saveRoute({
                    'origin_name': origin,
                    'destination_name': dest,
                    'stops': stopsCtrl.text
                        .split(',')
                        .map((name) => name.trim())
                        .where((name) => name.isNotEmpty)
                        .map((name) => {'name': name})
                        .toList(),
                    'province': province,
                    'default_driver_id': selectedDriverId,
                    'departure_time': dep,
                    'return_time': ret,
                    'max_seats': seats,
                    'min_quorum_pct': quorum,
                    'min_price_kz': price,
                    'service_days': days,
                    if (isNew) 'is_active': true,
                  }, id: route?['id']?.toString());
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
    return _pageBody(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked = constraints.maxWidth < 820;
            final form = _panel(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Comissão e desconto',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Valores globais lidos pelas RPCs no servidor. O cliente não envia preços, comissão nem desconto.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 20),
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
                  const SizedBox(height: 20),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: _savingSettings ? null : _savePricingSettings,
                      icon: _savingSettings
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_outlined, size: 18),
                      label: const Text('Guardar configurações'),
                    ),
                  ),
                ],
              ),
            );
            final aside = Column(
              children: [
                _pricingNote(
                  icon: Icons.shield_outlined,
                  title: 'Calculado no servidor',
                  body:
                      'A comissão e o desconto são aplicados nas RPCs. Alterar aqui afecta os próximos contratos, sem o cliente enviar valores.',
                ),
                const SizedBox(height: 12),
                _pricingNote(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Carteira KupON',
                  body:
                      'O desconto percentual só se aplica quando o passageiro paga com a carteira. Pagamentos por agente usam o preço bruto.',
                ),
              ],
            );
            if (stacked) {
              return Column(
                children: [form, const SizedBox(height: 12), aside],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: form),
                const SizedBox(width: 12),
                Expanded(flex: 2, child: aside),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _pricingNote({
    required IconData icon,
    required String title,
    required String body,
  }) {
    return _panel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppTheme.primaryContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(body, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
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
  List<Map<String, dynamic>> get _filteredEnrollments {
    final query = _enrollmentSearchCtrl.text.trim().toLowerCase();
    return _enrollments.where((enrollment) {
      final status = enrollment['status']?.toString() ?? '';
      if (_enrollmentStatusFilter != 'all' &&
          status != _enrollmentStatusFilter) {
        return false;
      }
      final route = enrollment['contract_routes'] is Map
          ? Map<String, dynamic>.from(enrollment['contract_routes'] as Map)
          : <String, dynamic>{};
      if (_provinceFilterName != null &&
          route['province']?.toString() != _provinceFilterName) {
        return false;
      }
      if (query.isEmpty) return true;
      final searchable = [
        route['origin_name'],
        route['destination_name'],
        route['province'],
        enrollment['payment_reference'],
        enrollment['agent_reservation_code'],
        enrollment['passenger_id'],
      ].join(' ').toLowerCase();
      return searchable.contains(query);
    }).toList();
  }

  Widget _buildEnrollmentsTab() {
    final active = _enrollments.where((e) => e['status'] == 'active').length;
    final pending = _enrollments
        .where((e) => e['status'] == 'pending_agent')
        .length;
    final paidTotal = _enrollments.fold<int>(0, (sum, e) {
      if (e['paid_at'] == null) return sum;
      final gross = (e['gross_amount_kz'] as num?)?.toInt() ?? 0;
      final discount = (e['discount_kz'] as num?)?.toInt() ?? 0;
      final refunded = (e['refunded_total_kz'] as num?)?.toInt() ?? 0;
      return sum + (gross - discount - refunded).clamp(0, 1 << 31).toInt();
    });
    final visible = _filteredEnrollments;
    return _pageBody(
      children: [
        _buildOverviewStrip([
          _overviewMetric(
            icon: Icons.receipt_long_rounded,
            label: 'Inscrições',
            value: '${_enrollments.length}',
          ),
          _overviewMetric(
            icon: Icons.check_circle_outline_rounded,
            label: 'Activas',
            value: '$active',
            accent: _ok,
          ),
          _overviewMetric(
            icon: Icons.hourglass_top_rounded,
            label: 'A aguardar pagamento',
            value: '$pending',
            accent: _warn,
          ),
          _overviewMetric(
            icon: Icons.account_balance_wallet_outlined,
            label: 'Líquido carregado',
            value: _money(paidTotal),
            accent: AppTheme.primaryContainer,
          ),
        ]),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: AdminProvinceFilter(
            value: _provinceFilterId,
            onChanged: (id, name) => setState(() {
              _provinceFilterId = id;
              _provinceFilterName = name;
            }),
          ),
        ),
        const SizedBox(height: 10),
        _toolbar(
          controller: _enrollmentSearchCtrl,
          hint: 'Pesquisar rota, passageiro ou referência',
          filters: const [
            ('Todas', 'all'),
            ('Activas', 'active'),
            ('Pendentes', 'pending_agent'),
            ('Canceladas', 'cancelled'),
            ('Expiradas', 'expired'),
            ('Concluídas', 'completed'),
          ],
          selected: _enrollmentStatusFilter,
          onFilter: (v) => setState(() => _enrollmentStatusFilter = v),
          resultLabel: _enrollments.isEmpty
              ? null
              : '${visible.length} de ${_enrollments.length}',
        ),
        const SizedBox(height: 14),
        if (_enrollments.isEmpty)
          _emptyState(
            icon: Icons.receipt_long_outlined,
            title: 'Sem inscrições ainda',
            message: 'As novas inscrições de passageiros aparecerão aqui.',
          )
        else if (visible.isEmpty)
          _emptyState(
            icon: Icons.search_off_rounded,
            title: 'Nenhuma inscrição encontrada',
            message: 'Experimente outro termo de pesquisa ou estado.',
          )
        else
          _cardGrid(visible.map(_enrollmentCard).toList()),
      ],
    );
  }

  Widget _enrollmentCard(Map<String, dynamic> e) {
    final route = e['contract_routes'] is Map
        ? Map<String, dynamic>.from(e['contract_routes'] as Map)
        : <String, dynamic>{};
    final status = e['status']?.toString() ?? '';
    final eligibleRefund = _canRefund(e);
    final pendingAgent = status == 'pending_agent';
    final canReplaceDriver = status == 'active' || status == 'pending_agent';
    final discount = (e['discount_kz'] as num?)?.toInt() ?? 0;
    final gross = (e['gross_amount_kz'] as num?)?.toInt() ?? 0;
    final paid = gross - discount;
    final refunded = (e['refunded_total_kz'] as num?)?.toInt() ?? 0;
    final paidAt = e['paid_at']?.toString();
    final payRef = e['payment_reference']?.toString();
    final method = e['payment_method'] == 'wallet' ? 'Carteira' : 'Agente';
    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${route['province'] ?? 'Rota'} · $method',
                      style: const TextStyle(
                        fontSize: 10,
                        letterSpacing: .7,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${route['origin_name'] ?? 'Origem'} → ${route['destination_name'] ?? 'Destino'}',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _statusPill(_statusLabel(status), _statusColor(status)),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${e['service_start_date']} — ${e['service_end_date']}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _metaChip(
                Icons.person_outline_rounded,
                _shortId(e['passenger_id']?.toString()),
              ),
              _metaChip(
                Icons.directions_car_filled_outlined,
                _driverLabel(e['driver_id']?.toString()),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _moneyBit('Pago', _money(paid), emphasize: true),
                _moneyBit('Bruto', _money(gross)),
                _moneyBit('Desconto', _money(discount)),
                _moneyBit('Reembolso', _money(refunded)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                paidAt == null
                    ? Icons.schedule_rounded
                    : Icons.verified_outlined,
                size: 14,
                color: paidAt == null ? _warn : _ok,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  paidAt == null
                      ? 'Pagamento por confirmar'
                      : 'Pago em $paidAt · ref ${payRef ?? '—'}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
          if (pendingAgent) ...[
            const SizedBox(height: 4),
            Text(
              'Reserva ${e['agent_reservation_code'] ?? '—'} · expira ${e['agent_expires_at'] ?? '—'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (pendingAgent)
                FilledButton.icon(
                  onPressed: () => _confirmAgentPayment(e),
                  icon: const Icon(Icons.check_circle_outline, size: 16),
                  label: const Text('Confirmar pagamento'),
                ),
              if (eligibleRefund)
                OutlinedButton.icon(
                  onPressed: () => _refundDialog(e),
                  icon: const Icon(Icons.currency_exchange, size: 16),
                  label: const Text('Reembolsar'),
                ),
              if (canReplaceDriver)
                TextButton.icon(
                  onPressed: () => _replaceDriverDialog(e),
                  icon: const Icon(Icons.swap_horiz, size: 16),
                  label: const Text('Motorista'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metaChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppTheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  Widget _moneyBit(String label, String value, {bool emphasize = false}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 9,
              letterSpacing: .5,
              fontWeight: FontWeight.w700,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: emphasize ? AppTheme.primaryContainer : AppTheme.onSurface,
            ),
          ),
        ],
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
                        onSelected: (_) =>
                            setDialogState(() => method = 'wallet_credit'),
                      ),
                      ChoiceChip(
                        label: const Text('Pagamento externo'),
                        selected: method == 'external_manual',
                        onSelected: (_) =>
                            setDialogState(() => method = 'external_manual'),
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
                  setDialogState(() => error = 'A justificação é obrigatória.');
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
                  setDialogState(() => error = 'Reembolso recusado: $err');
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
    required Future<Map<String, dynamic>> Function(
      String driverId,
      String reason,
    )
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
                    onChanged: (value) =>
                        setDialogState(() => driverId = value),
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
                  setDialogState(() => error = 'Seleccione um motorista.');
                  return;
                }
                if (reason.isEmpty) {
                  setDialogState(() => error = 'A justificação é obrigatória.');
                  return;
                }
                try {
                  await onConfirm(driverId!, reason);
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, true);
                  }
                } catch (err) {
                  setDialogState(() => error = 'Operação recusada: $err');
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
    final open = _runs.where((r) => r['status'] == 'open').length;
    final quorumMet = _runs.where((r) => r['status'] == 'quorum_met').length;
    final closed = _runs
        .where((r) => r['status'] == 'completed' || r['status'] == 'cancelled')
        .length;
    final visibleRuns = _provinceFilterName == null
        ? _runs
        : _runs.where((r) {
            final route = r['contract_routes'] is Map
                ? Map<String, dynamic>.from(r['contract_routes'] as Map)
                : <String, dynamic>{};
            return route['province']?.toString() == _provinceFilterName;
          }).toList();
    return _pageBody(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: AdminProvinceFilter(
            value: _provinceFilterId,
            onChanged: (id, name) => setState(() {
              _provinceFilterId = id;
              _provinceFilterName = name;
            }),
          ),
        ),
        const SizedBox(height: 10),
        _buildOverviewStrip([
          _overviewMetric(
            icon: Icons.calendar_month_rounded,
            label: 'Saídas',
            value: '${_runs.length}',
          ),
          _overviewMetric(
            icon: Icons.groups_rounded,
            label: 'Quórum atingido',
            value: '$quorumMet',
            accent: _ok,
          ),
          _overviewMetric(
            icon: Icons.timelapse_rounded,
            label: 'Em preparação',
            value: '$open',
            accent: _warn,
          ),
          _overviewMetric(
            icon: Icons.event_available_rounded,
            label: 'Encerradas',
            value: '$closed',
            accent: _info,
          ),
        ]),
        const SizedBox(height: 16),
        if (_runs.isEmpty)
          _emptyState(
            icon: Icons.event_busy_rounded,
            title: 'Sem saídas programadas',
            message:
                'As saídas são criadas quando os passageiros aderem a uma rota.',
          )
        else if (visibleRuns.isEmpty)
          _emptyState(
            icon: Icons.search_off_rounded,
            title: 'Nenhuma saída nesta província',
            message: 'Altere o filtro de província.',
          )
        else
          _cardGrid(visibleRuns.map(_runCard).toList()),
      ],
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
        .where((e) => e['status'] == 'active' || e['status'] == 'pending_agent')
        .toList();
    final maxSeats = (run['max_seats'] as num?)?.toInt() ?? 0;
    final required = (run['quorum_required'] as num?)?.toInt() ?? 0;
    final status = run['status']?.toString() ?? '';
    final closed = status == 'cancelled' || status == 'completed';
    final drivers = active
        .map((e) => _driverLabel(e['driver_id']?.toString()))
        .toSet()
        .join(', ');
    final statusColor = status == 'cancelled'
        ? _danger
        : status == 'quorum_met'
        ? _ok
        : status == 'completed'
        ? _info
        : _warn;
    final seatProgress = maxSeats <= 0
        ? 0.0
        : (occupied.length / maxSeats).clamp(0.0, 1.0);
    final quorumProgress = required <= 0
        ? 0.0
        : (active.length / required).clamp(0.0, 1.0);
    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (route['province']?.toString().isNotEmpty ?? false)
                          ? route['province'].toString().toUpperCase()
                          : 'SAÍDA',
                      style: const TextStyle(
                        fontSize: 10,
                        letterSpacing: .8,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${route['origin_name'] ?? 'Origem'} → ${route['destination_name'] ?? 'Destino'}',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _statusPill(_statusLabel(status), statusColor),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${run['service_start_date']} — ${run['service_end_date']}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          _progressRow(
            label: 'Ocupação',
            value: '${occupied.length}/$maxSeats',
            progress: seatProgress,
            color: AppTheme.primaryContainer,
          ),
          const SizedBox(height: 12),
          _progressRow(
            label: 'Quórum confirmado',
            value: '${active.length}/$required',
            progress: quorumProgress,
            color: _ok,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(
                Icons.directions_car_filled_outlined,
                size: 16,
                color: AppTheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  drivers.isEmpty ? 'Sem motorista atribuído' : drivers,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              if (!closed)
                // Sem largura mínima finita rebenta dentro de um Row: o tema
                // do FilledButton exige largura infinita.
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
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
                  icon: const Icon(Icons.assignment_ind_outlined, size: 16),
                  label: const Text('Atribuir'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _progressRow({
    required String label,
    required String value,
    required double progress,
    required Color color,
  }) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label, style: Theme.of(context).textTheme.bodySmall),
            ),
            Text(
              value,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 6,
            backgroundColor: AppTheme.surfaceContainerHighest,
            color: color,
          ),
        ),
      ],
    );
  }
}
