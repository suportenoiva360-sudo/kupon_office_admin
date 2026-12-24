import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:kupon_office_admin/app/theme/app_theme.dart';
import 'package:kupon_office_admin/app/widgets/kupon_loader.dart';
import 'package:kupon_office_admin/repositories/revenue_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/payment_requests_section.dart';
import 'package:kupon_office_admin/core/widgets/app_snackbar.dart';

import 'package:kupon_office_admin/app/widgets/admin_entrance.dart';
class AdminFinanceiroPage extends StatefulWidget {
  const AdminFinanceiroPage({super.key});

  @override
  State<AdminFinanceiroPage> createState() => _AdminFinanceiroPageState();
}

class _AdminFinanceiroPageState extends State<AdminFinanceiroPage>
    with SingleTickerProviderStateMixin {
  final _db = Supabase.instance.client;
  final _revenueRepo = RevenueRepository();
  late final TabController _tabCtrl;

  bool _loading = true;
  String _searchQuery = '';
  String _selectedStatusFilter =
      'all'; // 'all', 'completed', 'pending', 'failed'

  /// Período do bloco de receitas: today, 7d, 30d ou month (mês corrente).
  String _revenuePeriod = 'month';
  RevenueSummary? _revenue;

  List<Map<String, dynamic>> _transactions = [];
  List<Map<String, dynamic>> _pendingTopups = [];
  List<Map<String, dynamic>> _pendingSubs = [];

  int _pendingWithdrawsCount = 0;
  int _pendingWithdrawsAmount = 0;
  int _pendingTopupsAmount = 0;
  int _pendingSubsAmount = 0;
  String? _busyKey;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 6, vsync: this);
    _tabCtrl.addListener(_handleTabChanged);
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final txFuture = _db
          .from('credit_transactions')
          .select('*, users!inner(id, name, photo_url, phone)')
          .order('created_at', ascending: false)
          .limit(100);
      final topupsFuture = _db.rpc('admin_get_pending_topups');
      final subsFuture = _db.rpc('admin_get_pending_subscriptions');
      final revenueFuture = _fetchRevenue();

      final list = List<Map<String, dynamic>>.from(await txFuture);
      final topups = List<Map<String, dynamic>>.from(
        (await topupsFuture) as List? ?? const [],
      );
      final subs = List<Map<String, dynamic>>.from(
        (await subsFuture) as List? ?? const [],
      );
      final revenueSummary = await revenueFuture;

      if (mounted) {
        int pendingWithCount = 0;
        int pendingWithAmount = 0;

        for (final t in list) {
          final amount = (t['amount'] as num?)?.toInt() ?? 0;
          final type = t['type'] as String? ?? '';
          final status = t['status'] as String? ?? '';

          if (type == 'withdraw' && status == 'pending') {
            pendingWithCount++;
            pendingWithAmount += amount.abs();
          }
        }

        int topupsAmount = 0;
        for (final t in topups) {
          topupsAmount += (t['amount'] as num?)?.toInt() ?? 0;
        }

        int subsAmount = 0;
        for (final s in subs) {
          subsAmount += (s['price'] as num?)?.toInt() ?? 0;
        }

        setState(() {
          _transactions = list;
          _pendingTopups = topups;
          _pendingSubs = subs;
          _revenue = revenueSummary;
          _pendingWithdrawsCount = pendingWithCount;
          _pendingWithdrawsAmount = pendingWithAmount;
          _pendingTopupsAmount = topupsAmount;
          _pendingSubsAmount = subsAmount;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ── Receitas separadas ────────────────────────────────────────────────────

  /// Intervalo do bloco de receitas. O fim é exclusivo na RPC.
  ({DateTime start, DateTime end}) get _revenueRange {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_revenuePeriod) {
      case 'today':
        return (start: today, end: now);
      case '7d':
        return (start: today.subtract(const Duration(days: 6)), end: now);
      case '30d':
        return (start: today.subtract(const Duration(days: 29)), end: now);
      default:
        return (start: DateTime(now.year, now.month, 1), end: now);
    }
  }

  Future<RevenueSummary?> _fetchRevenue() async {
    final range = _revenueRange;
    try {
      return await _revenueRepo.summary(start: range.start, end: range.end);
    } catch (_) {
      // O bloco de receitas não deve derrubar o resto da página.
      return null;
    }
  }

  Future<void> _setRevenuePeriod(String period) async {
    if (_revenuePeriod == period) return;
    setState(() {
      _revenuePeriod = period;
      _revenue = null;
    });
    final summary = await _fetchRevenue();
    if (!mounted || summary == null) return;
    setState(() => _revenue = summary);
  }

  void _handleTabChanged() {
    // O listener dispara também durante o dispose do controller; sem o guard
    // de `mounted`, o setState era chamado sobre um Element desativado e o
    // framework rebuiia com dependências já nulas.
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabCtrl.removeListener(_handleTabChanged);
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: AdminEntrance(
        key: ValueKey('admin_financeiro_page_entrance'),
        duration: const Duration(milliseconds: 320),
        offsetY: 12,
        child: SafeArea(
        child: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  MediaQuery.sizeOf(context).width < 600 ? 16 : 24,
                  20,
                  MediaQuery.sizeOf(context).width < 600 ? 16 : 24,
                  12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeaderBar(),
                    const SizedBox(height: 18),
                    _buildRevenuePeriodSelector(),
                    const SizedBox(height: 10),
                    _buildKpiSection(),
                    const SizedBox(height: 18),
                    _buildSearchBarAndFilter(),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _SliverTabBarDelegate(
                TabBar(
                  controller: _tabCtrl,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  padding: EdgeInsets.symmetric(
                    horizontal: MediaQuery.sizeOf(context).width < 600
                        ? 16
                        : 24,
                  ),
                  indicatorColor: AppTheme.primaryContainer,
                  indicatorWeight: 3,
                  indicatorSize: TabBarIndicatorSize.label,
                  dividerColor: AppTheme.outlineVariant.withValues(alpha: 0.3),
                  labelColor: AppTheme.primaryContainer,
                  unselectedLabelColor: const Color(
                    0xFFE2BFB0,
                  ).withValues(alpha: 0.6),
                  labelStyle: GoogleFonts.spaceGrotesk(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                  unselectedLabelStyle: GoogleFonts.spaceGrotesk(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                  tabs: [
                    Tab(
                      child: _tabLabel(
                        icon: Icons.receipt_long_rounded,
                        text: 'Todas',
                        count: _transactions.length,
                        badgeColor: AppTheme.primaryContainer,
                      ),
                    ),
                    Tab(
                      child: _tabLabel(
                        icon: Icons.arrow_circle_up_rounded,
                        text: 'Saques',
                        count: _pendingWithdrawsCount,
                        badgeColor: const Color(0xFFF5C842),
                        showCountWhenZero: false,
                      ),
                    ),
                    Tab(
                      child: _tabLabel(
                        icon: Icons.directions_car_rounded,
                        text: 'Corridas',
                        count: _transactions
                            .where((t) => t['type'] == 'ride_payment')
                            .length,
                        badgeColor: const Color(0xFF4CAF88),
                      ),
                    ),
                    Tab(
                      child: _tabLabel(
                        icon: Icons.currency_exchange_rounded,
                        text: 'Top-ups',
                        count: _pendingTopups.length,
                        badgeColor: const Color(0xFFFF6B00),
                        showCountWhenZero: false,
                      ),
                    ),
                    Tab(
                      child: _tabLabel(
                        icon: Icons.workspace_premium_rounded,
                        text: 'Assinaturas',
                        count: _pendingSubs.length,
                        badgeColor: const Color(0xFF4CAF88),
                        showCountWhenZero: false,
                      ),
                    ),
                    Tab(
                      child: _tabLabel(
                        icon: Icons.account_balance_wallet_rounded,
                        text: 'Pagamentos',
                        count: 0,
                        badgeColor: const Color(0xFFB08A3F),
                        showCountWhenZero: false,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          body: _loading
              ? const Center(child: KuponLoader())
              : TabBarView(
                  controller: _tabCtrl,
                  children: [
                    _buildList(),
                    _buildList(filter: (t) => t['type'] == 'withdraw'),
                    _buildList(filter: (t) => t['type'] == 'ride_payment'),
                    _buildPendingTopups(),
                    _buildPendingSubs(),
                    PaymentRequestsSection(
                      adminId: _db.auth.currentUser?.id ?? '',
                    ),
                  ],
                ),
        ),
      ),
      ),
    );
  }

  Widget _tabLabel({
    required IconData icon,
    required String text,
    required int count,
    required Color badgeColor,
    bool showCountWhenZero = true,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16),
        const SizedBox(width: 8),
        Text(text),
        if (count > 0 || showCountWhenZero) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: count > 0 ? 0.2 : 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: badgeColor.withValues(alpha: count > 0 ? 0.4 : 0.15),
              ),
            ),
            child: Text(
              '$count',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: count > 0
                    ? badgeColor
                    : const Color(0xFFE2BFB0).withValues(alpha: 0.5),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildHeaderBar() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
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
            Icons.account_balance_wallet_rounded,
            color: AppTheme.primaryContainer,
            size: 22,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      'Tarifas e Finanças',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFFE5E2E1),
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryContainer.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'AO VIVO',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primaryContainer,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'Liquidações de corridas, saques, top-ups manuais e subscrições',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 12,
                  color: const Color(0xFFE2BFB0).withValues(alpha: 0.7),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Cancelamentos e dívidas',
          onPressed: () => context.go('/cancelamentos'),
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
              Icons.cancel_presentation_rounded,
              color: Color(0xFFE5E2E1),
              size: 18,
            ),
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

  /// Seletor do período que alimenta o bloco de receitas.
  ///
  /// O mesmo intervalo é aplicado a todos os cartões (empresa, motoristas e
  /// assinantes) para que os números sejam comparáveis entre si.
  Widget _buildRevenuePeriodSelector() {
    const options = <({String id, String label})>[
      (id: 'today', label: 'Hoje'),
      (id: '7d', label: '7 dias'),
      (id: '30d', label: '30 dias'),
      (id: 'month', label: 'Mês corrente'),
    ];

    return Row(
      children: [
        Icon(
          Icons.calendar_month_rounded,
          size: 14,
          color: const Color(0xFFE2BFB0).withValues(alpha: 0.6),
        ),
        const SizedBox(width: 6),
        Text(
          'Receitas',
          style: GoogleFonts.spaceGrotesk(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: const Color(0xFFE2BFB0).withValues(alpha: 0.7),
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final option in options) ...[
                  _periodChip(
                    label: option.label,
                    selected: _revenuePeriod == option.id,
                    onTap: () => _setRevenuePeriod(option.id),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ),
        if (_revenue == null)
          Text(
            'sem dados',
            style: GoogleFonts.spaceGrotesk(
              fontSize: 10,
              color: const Color(0xFFE2BFB0).withValues(alpha: 0.45),
            ),
          ),
      ],
    );
  }

  Widget _periodChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryContainer.withValues(alpha: 0.16)
              : AppTheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? AppTheme.primaryContainer.withValues(alpha: 0.7)
                : AppTheme.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.spaceGrotesk(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: selected
                ? const Color(0xFFFFB27A)
                : const Color(0xFFE2BFB0).withValues(alpha: 0.7),
          ),
        ),
      ),
    );
  }

  /// Cartões de receitas separadas.
  ///
  /// Modelo comercial KupON: receita da plataforma vem dos pacotes dos motoristas
  /// e das assinaturas pagas; não existe comissão por viagem.
  /// Top-ups não são receita até serem gastos.
  Widget _buildKpiSection() {
    final rev = _revenue;
    String money(int? v) => v == null ? '—' : '${_fmt(v)} Kup';

    final cards = <Widget>[
      _kpiCard(
        title: 'RECEITA DA EMPRESA',
        value: money(rev?.companyTotal),
        icon: Icons.account_balance_wallet_rounded,
        color: const Color(0xFFFF6B00),
        subtitle: rev == null
            ? 'Assinaturas pagas + pacotes aprovados'
            : 'Assin. ${_fmt(rev.subscriptionRevenue)} · Pacotes '
                  '${_fmt(rev.packageRevenue)}',
      ),
      _kpiCard(
        title: 'MOTORISTAS',
        value: money(rev?.driverNet),
        icon: Icons.drive_eta_rounded,
        color: const Color(0xFF4CAF88),
        subtitle: rev == null
            ? 'Ganhos dos motoristas no período'
            : 'Ganhos de ${rev.drivers} motoristas · '
                  '${_fmt(rev.grossFares)} Kup em tarifas e gorjetas',
      ),
      _kpiCard(
        title: 'ASSINANTES',
        value: rev == null ? '—' : '${rev.activeSubscribers}',
        icon: Icons.workspace_premium_rounded,
        color: const Color(0xFF5AB0FF),
        subtitle: rev == null
            ? 'Ativos com pagamento confirmado'
            : '${rev.newSubscribers} novos · '
                  '${_fmt(rev.subscriptionRevenue)} Kup',
      ),
      _kpiCard(
        title: 'CORRIDAS / GMV',
        value: rev == null ? '—' : '${rev.trips}',
        icon: Icons.route_rounded,
        color: const Color(0xFFB388FF),
        subtitle: rev == null
            ? 'Volume de tarifas no período'
            : '${_fmt(rev.grossFares)} Kup em tarifas',
      ),
      _kpiCard(
        title: 'SAQUES PENDENTES',
        value: '$_pendingWithdrawsCount',
        icon: Icons.hourglass_top_rounded,
        color: const Color(0xFFF5C842),
        subtitle: '${_fmt(_pendingWithdrawsAmount)} Kup aguardando',
      ),
      _kpiCard(
        title: 'TOP-UPS PENDENTES',
        value: '${_pendingTopups.length}',
        icon: Icons.currency_exchange_rounded,
        color: const Color(0xFF26C6DA),
        subtitle:
            '${_fmt(_pendingTopupsAmount)} Kup a confirmar · '
            'não é receita até ser gasto',
      ),
      _kpiCard(
        title: 'ASSINATURAS PENDENTES',
        value: '${_pendingSubs.length}',
        icon: Icons.pending_actions_rounded,
        color: const Color(0xFFFF8A65),
        subtitle: '${_fmt(_pendingSubsAmount)} Kup em validação',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 12.0;
        final columns = constraints.maxWidth >= 1180
            ? 4
            : constraints.maxWidth >= 860
            ? 3
            : constraints.maxWidth >= 560
            ? 2
            : 1;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final card in cards) SizedBox(width: width, child: card),
          ],
        );
      },
    );
  }

  Widget _kpiCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.22)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFFE2BFB0).withValues(alpha: 0.65),
                    letterSpacing: 0.6,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 14),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: color,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 10.5,
              color: const Color(0xFFE2BFB0).withValues(alpha: 0.5),
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBarAndFilter() {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 42,
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppTheme.outlineVariant.withValues(alpha: 0.35),
              ),
            ),
            child: TextField(
              onChanged: (v) =>
                  setState(() => _searchQuery = v.trim().toLowerCase()),
              style: GoogleFonts.spaceGrotesk(
                fontSize: 13,
                color: const Color(0xFFE5E2E1),
              ),
              decoration: InputDecoration(
                hintText: 'Pesquisar por usuário, telefone, ID ou tipo...',
                hintStyle: GoogleFonts.spaceGrotesk(
                  fontSize: 12,
                  color: const Color(0xFFE2BFB0).withValues(alpha: 0.4),
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: Color(0xFFE2BFB0),
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 16),
                        onPressed: () => setState(() => _searchQuery = ''),
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: AppTheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppTheme.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _selectedStatusFilter,
              dropdownColor: AppTheme.surfaceContainerHigh,
              icon: const Icon(
                Icons.filter_list_rounded,
                size: 16,
                color: AppTheme.primaryContainer,
              ),
              style: GoogleFonts.spaceGrotesk(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFFE5E2E1),
              ),
              items: const [
                DropdownMenuItem(value: 'all', child: Text('Status: Todos')),
                DropdownMenuItem(value: 'completed', child: Text('Concluídos')),
                DropdownMenuItem(value: 'pending', child: Text('Pendentes')),
                DropdownMenuItem(
                  value: 'failed',
                  child: Text('Falhados/Cancelados'),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _selectedStatusFilter = v);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildList({bool Function(Map<String, dynamic>)? filter}) {
    var items = filter == null
        ? _transactions
        : _transactions.where(filter).toList();

    if (_searchQuery.isNotEmpty) {
      items = items.where((t) {
        final user = t['users'] as Map<String, dynamic>? ?? {};
        final name = (user['name'] as String? ?? '').toLowerCase();
        final phone = (user['phone'] as String? ?? '').toLowerCase();
        final type = (t['type'] as String? ?? '').toLowerCase();
        final id = (t['id'] as String? ?? '').toLowerCase();
        final desc = (t['description'] as String? ?? '').toLowerCase();

        return name.contains(_searchQuery) ||
            phone.contains(_searchQuery) ||
            type.contains(_searchQuery) ||
            id.contains(_searchQuery) ||
            desc.contains(_searchQuery);
      }).toList();
    }

    if (_selectedStatusFilter != 'all') {
      items = items.where((t) {
        final status = (t['status'] as String? ?? 'completed').toLowerCase();
        if (_selectedStatusFilter == 'completed') return status == 'completed';
        if (_selectedStatusFilter == 'pending') return status == 'pending';
        if (_selectedStatusFilter == 'failed') {
          return status == 'failed' || status == 'cancelled';
        }
        return true;
      }).toList();
    }

    if (items.isEmpty) {
      return _emptyState(
        _searchQuery.isNotEmpty
            ? 'Nenhuma transação corresponde à pesquisa "$_searchQuery".'
            : 'Nenhuma transação registada nesta categoria.',
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      color: AppTheme.primaryContainer,
      backgroundColor: AppTheme.surfaceContainerLow,
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(
          MediaQuery.sizeOf(context).width < 600 ? 16 : 24,
          16,
          MediaQuery.sizeOf(context).width < 600 ? 16 : 24,
          32,
        ),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, i) => _buildTxTile(items[i]),
      ),
    );
  }

  Widget _buildTxTile(Map<String, dynamic> tx) {
    final user = tx['users'] as Map<String, dynamic>? ?? {};
    final name = user['name'] as String? ?? 'Usuário';
    final photo = user['photo_url'] as String?;
    final phone = user['phone'] as String?;
    final type = tx['type'] as String? ?? '–';
    final amount = (tx['amount'] as num?)?.toInt() ?? 0;
    final status = tx['status'] as String? ?? 'completed';
    final date = _fmtDate(tx['created_at']);
    final desc = tx['description'] as String?;

    final isDebit = type == 'withdraw' || type == 'ride_payment';
    final amountColor = isDebit
        ? const Color(0xFFCF6679)
        : const Color(0xFF4CAF88);
    final amountPrefix = isDebit ? '-' : '+';
    final isPendingWithdraw = type == 'withdraw' && status == 'pending';

    return InkWell(
      onTap: () => _showTransactionDetailModal(tx),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isPendingWithdraw
                ? const Color(0xFFF5C842).withValues(alpha: 0.4)
                : AppTheme.outlineVariant.withValues(alpha: 0.3),
            width: isPendingWithdraw ? 1.2 : 1,
          ),
          boxShadow: [
            if (isPendingWithdraw)
              BoxShadow(
                color: const Color(0xFFF5C842).withValues(alpha: 0.06),
                blurRadius: 10,
              ),
          ],
        ),
        child: Row(
          children: [
            _buildAvatar(photo, name),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFFE5E2E1),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      _typeChip(type),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      _statusDot(status),
                      const SizedBox(width: 6),
                      Text(
                        _statusText(status),
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _statusColor(status),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '•  $date',
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 11,
                          color: const Color(0xFFE2BFB0).withValues(alpha: 0.5),
                        ),
                      ),
                      if (phone != null && phone.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          '•  $phone',
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 11,
                            color: const Color(
                              0xFFE2BFB0,
                            ).withValues(alpha: 0.4),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (desc != null && desc.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      desc,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 11,
                        color: const Color(0xFFE2BFB0).withValues(alpha: 0.6),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '$amountPrefix ${_fmt(amount.abs())} Kup',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: amountColor,
                  ),
                ),
                if (isPendingWithdraw) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GestureDetector(
                        onTap: () => _confirmApproveWithdraw(
                          tx['id'] as String,
                          name,
                          amount.abs(),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF4CAF88,
                            ).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: const Color(
                                0xFF4CAF88,
                              ).withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.check_rounded,
                                size: 12,
                                color: Color(0xFF4CAF88),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'Aprovar',
                                style: GoogleFonts.spaceGrotesk(
                                  fontSize: 10,
                                  color: const Color(0xFF4CAF88),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatar(String? photo, String name) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [
            AppTheme.primaryContainer.withValues(alpha: 0.3),
            AppTheme.surfaceContainerHigh,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: AppTheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: ClipOval(
        child: photo != null && photo.isNotEmpty
            ? Image.network(
                photo,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _avatarFallback(name),
              )
            : _avatarFallback(name),
      ),
    );
  }

  Widget _avatarFallback(String name) {
    final initial = name.isNotEmpty ? name.substring(0, 1).toUpperCase() : '?';
    return Center(
      child: Text(
        initial,
        style: GoogleFonts.spaceGrotesk(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: AppTheme.primaryContainer,
        ),
      ),
    );
  }

  Widget _typeChip(String type) {
    final config = _getTypeConfig(type);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: config.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: config.color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(config.icon, size: 10, color: config.color),
          const SizedBox(width: 4),
          Text(
            config.label,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: config.color,
            ),
          ),
        ],
      ),
    );
  }

  _TypeConfig _getTypeConfig(String type) {
    switch (type) {
      case 'withdraw':
        return _TypeConfig(
          'Saque',
          const Color(0xFFCF6679),
          Icons.arrow_circle_up_rounded,
        );
      case 'ride_payment':
        return _TypeConfig(
          'Corrida',
          const Color(0xFFFF6B00),
          Icons.directions_car_rounded,
        );
      case 'topup':
        return _TypeConfig(
          'Recarga',
          const Color(0xFF4CAF88),
          Icons.add_circle_outline_rounded,
        );
      case 'transfer':
        return _TypeConfig(
          'Transferência',
          const Color(0xFF5AB0FF),
          Icons.swap_horiz_rounded,
        );
      case 'subscription':
        return _TypeConfig(
          'Assinatura',
          const Color(0xFFE2BFB0),
          Icons.card_membership_rounded,
        );
      case 'bonus':
        return _TypeConfig(
          'Bônus',
          const Color(0xFFF5C842),
          Icons.stars_rounded,
        );
      default:
        return _TypeConfig(
          type,
          const Color(0xFF9E9E9E),
          Icons.receipt_rounded,
        );
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'completed':
        return const Color(0xFF4CAF88);
      case 'pending':
        return const Color(0xFFF5C842);
      case 'failed':
      case 'cancelled':
        return const Color(0xFFCF6679);
      default:
        return const Color(0xFF9E9E9E);
    }
  }

  String _statusText(String status) {
    switch (status) {
      case 'completed':
        return 'Concluído';
      case 'pending':
        return 'Pendente';
      case 'failed':
        return 'Falhou';
      case 'cancelled':
        return 'Cancelado';
      default:
        return status;
    }
  }

  Widget _statusDot(String status) {
    final color = _statusColor(status);
    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.4), blurRadius: 4),
        ],
      ),
    );
  }

  Future<void> _confirmApproveWithdraw(
    String txId,
    String userName,
    int amount,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Aprovar Saque',
          style: GoogleFonts.spaceGrotesk(
            fontWeight: FontWeight.bold,
            color: const Color(0xFFE5E2E1),
          ),
        ),
        content: Text(
          'Deseja confirmar a liquidação de ${_fmt(amount)} Kup para $userName?',
          style: GoogleFonts.spaceGrotesk(color: const Color(0xFFE2BFB0)),
        ),
        actions: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(
                  'Cancelar',
                  style: GoogleFonts.spaceGrotesk(
                    color: const Color(0xFFE2BFB0),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF4CAF88),
                  minimumSize: const Size(64, 40),
                ),
                child: Text(
                  'Confirmar Saque',
                  style: GoogleFonts.spaceGrotesk(
                    color: Colors.black,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _approveWithdraw(txId);
    }
  }

  Future<void> _approveWithdraw(String txId) async {
    try {
      await _db
          .from('credit_transactions')
          .update({'status': 'completed'})
          .eq('id', txId);
      if (mounted) {
        showAdminSnackBar(
          context,
          message: 'Saque aprovado com sucesso!',
          type: AdminSnackType.success,
        );
      }
      _load();
    } catch (e) {
      if (mounted) {
        showAdminSnackBar(
          context,
          message: 'Erro ao aprovar saque: $e',
          type: AdminSnackType.error,
        );
      }
    }
  }

  Future<void> _runAction(
    String key,
    Future<void> Function() action,
    String successMsg,
  ) async {
    if (_busyKey != null) return;
    setState(() => _busyKey = key);
    try {
      await action();
      if (!mounted) return;
      showAdminSnackBar(
        context,
        message: successMsg,
        type: AdminSnackType.success,
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      showAdminSnackBar(
        context,
        message: 'Erro: $e',
        type: AdminSnackType.error,
      );
    } finally {
      if (mounted) setState(() => _busyKey = null);
    }
  }

  Widget _buildPendingTopups() {
    if (_pendingTopups.isEmpty) {
      return _emptyState('Sem recargas/top-ups pendentes de validação.');
    }
    return RefreshIndicator(
      onRefresh: _load,
      color: AppTheme.primaryContainer,
      backgroundColor: AppTheme.surfaceContainerLow,
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(
          MediaQuery.sizeOf(context).width < 600 ? 16 : 24,
          16,
          MediaQuery.sizeOf(context).width < 600 ? 16 : 24,
          32,
        ),
        itemCount: _pendingTopups.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          final t = _pendingTopups[i];
          final id = t['id'];
          final busy = _busyKey == id;
          final amount = (t['amount'] as num?)?.toInt() ?? 0;
          final name = t['name'] ?? 'Usuário';

          return _pendingCard(
            leading: Icons.currency_exchange_rounded,
            color: const Color(0xFFFF6B00),
            title: '$name • ${_fmt(amount)} Kup',
            subtitle:
                'Método: ${t['method'] ?? 'mobile_money'}${t['reference'] != null ? ' • Ref: ${t['reference']}' : ''}\nTel: ${t['phone'] ?? '—'} • Solicitado ${_fmtDate(t['created_at'])}',
            confirmTooltip: 'Confirmar recarga',
            rejectTooltip: 'Rejeitar recarga',
            confirmLabel: 'Aprovar Recarga',
            showReject: true,
            confirmEnabled: !busy,
            rejectEnabled: !busy,
            onConfirm: () => _runAction(
              id,
              () => _db.rpc('confirm_credit_topup', params: {'p_topup_id': id}),
              'Recarga de ${_fmt(amount)} Kup confirmada e creditada para $name.',
            ),
            onReject: () => _runAction(
              id,
              () => _db.rpc('reject_credit_topup', params: {'p_topup_id': id}),
              'Recarga rejeitada.',
            ),
          );
        },
      ),
    );
  }

  Widget _buildPendingSubs() {
    if (_pendingSubs.isEmpty) {
      return _emptyState('Sem assinaturas pendentes de validação.');
    }
    return RefreshIndicator(
      onRefresh: _load,
      color: AppTheme.primaryContainer,
      backgroundColor: AppTheme.surfaceContainerLow,
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(
          MediaQuery.sizeOf(context).width < 600 ? 16 : 24,
          16,
          MediaQuery.sizeOf(context).width < 600 ? 16 : 24,
          32,
        ),
        itemCount: _pendingSubs.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          final s = _pendingSubs[i];
          final id = s['id'];
          final busy = _busyKey == id;
          final price = (s['price'] as num?)?.toInt() ?? 0;
          final planName = s['plan_name'] ?? 'Plano';
          final name = s['name'] ?? 'Usuário';

          return _pendingCard(
            leading: Icons.workspace_premium_rounded,
            color: const Color(0xFF4CAF88),
            title: '$planName • ${_fmt(price)} Kup',
            subtitle:
                'Usuário: $name • Tel: ${s['phone'] ?? '—'}\nPedido realizado em ${_fmtDate(s['created_at'])} (Aguardando ativação)',
            confirmTooltip: 'Confirmar e ativar plano',
            rejectTooltip: 'Rejeitar assinatura',
            confirmLabel: 'Ativar Plano',
            showReject: true,
            confirmEnabled: !busy,
            rejectEnabled: !busy,
            onConfirm: () => _runAction(
              id,
              () => _db.rpc('confirm_subscription', params: {'p_sub_id': id}),
              'Assinatura do $planName ativada com sucesso para $name.',
            ),
            onReject: () => _runAction(
              id,
              () => _db.rpc('reject_subscription', params: {'p_sub_id': id}),
              'Assinatura rejeitada.',
            ),
          );
        },
      ),
    );
  }

  Widget _pendingCard({
    required IconData leading,
    required Color color,
    required String title,
    required String subtitle,
    required String confirmTooltip,
    String? rejectTooltip,
    required String confirmLabel,
    bool showReject = true,
    required bool confirmEnabled,
    bool rejectEnabled = false,
    required VoidCallback onConfirm,
    VoidCallback? onReject,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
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
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.15),
                  border: Border.all(color: color.withValues(alpha: 0.3)),
                ),
                child: Icon(leading, color: color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFFE5E2E1),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 11.5,
                        height: 1.4,
                        color: const Color(0xFFE2BFB0).withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFF2A2A2A)),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (showReject) ...[
                OutlinedButton.icon(
                  onPressed: rejectEnabled ? onReject : null,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFCF6679),
                    side: BorderSide(
                      color: const Color(0xFFCF6679).withValues(alpha: 0.4),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: Text(
                    'Rejeitar',
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              // `mainAxisSize: min` + filhos flexíveis não naturais (o spinner
              // no busy-state) fazem o botão receber largura infinita dentro
              // de Row/Cartões com largura não limitada. `Flexible` com
              // `fit: loose` delimita o botão à largura disponível da Row.
              Flexible(
                fit: FlexFit.loose,
                child: FilledButton.icon(
                  onPressed: confirmEnabled ? onConfirm : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF4CAF88),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: confirmEnabled
                      ? const Icon(Icons.check_circle_rounded, size: 16)
                      : const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        ),
                  label: Text(
                    confirmLabel,
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showTransactionDetailModal(Map<String, dynamic> tx) {
    final user = tx['users'] as Map<String, dynamic>? ?? {};
    final name = user['name'] as String? ?? 'Usuário';
    final photo = user['photo_url'] as String?;
    final phone = user['phone'] as String? ?? '–';
    final type = tx['type'] as String? ?? '–';
    final amount = (tx['amount'] as num?)?.toInt() ?? 0;
    final status = tx['status'] as String? ?? 'completed';
    final date = _fmtDate(tx['created_at']);
    final desc = tx['description'] as String? ?? '–';
    final id = tx['id'] as String? ?? '–';
    final balAfter = tx['balance_after'];

    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surfaceContainerLow,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      enableDrag: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          MediaQuery.sizeOf(ctx).width < 380 ? 16 : 24,
          12,
          MediaQuery.sizeOf(ctx).width < 380 ? 16 : 24,
          MediaQuery.viewInsetsOf(ctx).bottom +
              MediaQuery.paddingOf(ctx).bottom +
              20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 18),
              Row(
                children: [
                  _buildAvatar(photo, name),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFFE5E2E1),
                          ),
                        ),
                        Text(
                          'Tel: $phone',
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 12,
                            color: const Color(
                              0xFFE2BFB0,
                            ).withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _typeChip(type),
                ],
              ),
              const SizedBox(height: 20),
              const Divider(color: Color(0xFF2A2A2A)),
              const SizedBox(height: 12),
              _detailRow(
                'Valor',
                '${_fmt(amount.abs())} Kup',
                isHighlight: true,
              ),
              _detailRow('Status', _statusText(status)),
              _detailRow('Data / Hora', date),
              _detailRow('Descrição', desc),
              if (balAfter != null)
                _detailRow(
                  'Saldo após operação',
                  '${_fmt((balAfter as num).toInt())} Kup',
                ),
              _detailRow('ID da Transação', id),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.surfaceContainerHighest,
                    foregroundColor: const Color(0xFFE5E2E1),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Fechar',
                    style: GoogleFonts.spaceGrotesk(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value, {bool isHighlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 12.5,
              color: const Color(0xFFE2BFB0).withValues(alpha: 0.6),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: GoogleFonts.spaceGrotesk(
                fontSize: isHighlight ? 15 : 12.5,
                fontWeight: isHighlight ? FontWeight.w800 : FontWeight.w600,
                color: isHighlight
                    ? AppTheme.primaryContainer
                    : const Color(0xFFE5E2E1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(String text) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.surfaceContainerLow,
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppTheme.outlineVariant.withValues(alpha: 0.3),
                ),
              ),
              child: const Icon(
                Icons.receipt_long_outlined,
                size: 40,
                color: Color(0xFFE2BFB0),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              text,
              textAlign: TextAlign.center,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 13.5,
                color: const Color(0xFFE2BFB0).withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmt(int v) => v.toString().replaceAllMapped(
    RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]}.',
  );

  String _fmtDate(dynamic v) {
    if (v is! String || v.isEmpty) return '–';
    final d = DateTime.tryParse(v);
    if (d == null) return '–';
    final local = d.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month $hour:$minute';
  }
}

class _TypeConfig {
  final String label;
  final Color color;
  final IconData icon;

  _TypeConfig(this.label, this.color, this.icon);
}

/// O TabBar vive dentro de um SliverPersistentHeaderDelegate. Os extents têm
/// de ser constantes e maiores que zero: durante o layout (ex. primeira frame
/// ou resize do splitter) o delegate pode ser consultado antes de o widget
/// estar montado, e `tabBar.preferredSize` com extents dinâmicos faz o
/// framework lançar "Null check operator used on a null value" (gestures /
/// scheduler library) em vez de mostrar o erro normalmente.
class _SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  final double extent;

  _SliverTabBarDelegate(this.tabBar)
    : extent = tabBar.preferredSize.height.clamp(48.0, double.infinity);

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(color: AppTheme.surface, child: tabBar);
  }

  @override
  bool shouldRebuild(_SliverTabBarDelegate oldDelegate) {
    return tabBar != oldDelegate.tabBar || extent != oldDelegate.extent;
  }
}
