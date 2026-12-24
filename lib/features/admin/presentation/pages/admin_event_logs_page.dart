import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:kupon_office_admin/app/theme/app_theme.dart';
import 'package:kupon_office_admin/app/widgets/kupon_loader.dart';

import 'package:kupon_office_admin/app/widgets/admin_entrance.dart';
class AdminEventLogsPage extends StatefulWidget {
  final String initialQuery;

  const AdminEventLogsPage({super.key, this.initialQuery = ''});

  @override
  State<AdminEventLogsPage> createState() => _AdminEventLogsPageState();
}

class _AdminEventLogsPageState extends State<AdminEventLogsPage> {
  static const _limit = 300;
  final _db = Supabase.instance.client;
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  bool _failed = false;
  String _severity = 'all';
  String _category = 'all';
  String _period = '7';
  List<Map<String, dynamic>> _rows = [];
  final Set<String> _expanded = {};

  @override
  void initState() {
    super.initState();
    _searchCtrl.text = widget.initialQuery;
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final diagnosticQuery = _searchCtrl.text.trim();
      final isDiagnosticCode = RegExp(r'^[0-9a-fA-F]{12}$').hasMatch(diagnosticQuery);
      final since = DateTime.now().toUtc().subtract(
        Duration(days: isDiagnosticCode ? 90 : (int.tryParse(_period) ?? 7)),
      );
      var request = _db
          .from('app_event_logs')
          .select(
            'id,user_id,event_name,category,severity,app_role,platform,'
            'app_version,build_number,session_id,diagnostic_code,correlation_id,'
            'occurred_at,created_at,properties',
          )
          .gte('occurred_at', since.toIso8601String());
      final diagnosticCode = _searchCtrl.text.trim();
      if (RegExp(r'^[0-9a-fA-F]{12}$').hasMatch(diagnosticCode)) {
        request = request.eq('diagnostic_code', diagnosticCode.toUpperCase());
      } else if (RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F-]{27}$',
      ).hasMatch(diagnosticCode)) {
        request = request.eq('session_id', diagnosticCode);
      }
      final data = await request
          .order('occurred_at', ascending: false)
          .limit(_limit);
      if (!mounted) return;
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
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
    final q = _searchCtrl.text.trim().toLowerCase();
    return _rows.where((row) {
      if (_severity != 'all' && row['severity'] != _severity) return false;
      if (_category != 'all' && row['category'] != _category) return false;
      if (q.isEmpty) return true;
      final props = row['properties'] is Map
          ? (row['properties'] as Map).entries.map((e) => '${e.key}:${e.value}').join(' ')
          : '';
      final haystack = [
        row['event_name'], row['category'], row['severity'], row['user_id'],
        row['session_id'], row['diagnostic_code'], row['correlation_id'], row['platform'], props,
      ].whereType<Object>().join(' ').toLowerCase();
      final sessionId = row['session_id']?.toString().toLowerCase() ?? '';
      return haystack.contains(q) || sessionId.endsWith(q);
    }).toList();
  }

  int get _errors => _rows.where((e) => const {'error', 'critical'}.contains(e['severity'])).length;
  int get _warnings => _rows.where((e) => e['severity'] == 'warning').length;

  @override
  Widget build(BuildContext context) {
    final rows = _filtered;
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: AdminEntrance(
        key: ValueKey('admin_event_logs_page_entrance'),
        duration: const Duration(milliseconds: 320),
        offsetY: 12,
        child: _loading
          ? const Center(child: KuponLoader())
          : RefreshIndicator(
              color: AppTheme.primaryContainer,
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 24),
                children: [
                  _header(),
                  const SizedBox(height: 18),
                  _summary(),
                  const SizedBox(height: 18),
                  _filters(),
                  const SizedBox(height: 14),
                  if (_failed)
                    _message('Não foi possível carregar os eventos. Verifique a ligação e as permissões administrativas.')
                  else if (rows.isEmpty)
                    _message('Não existem eventos para os filtros seleccionados.')
                  else ...[
                    Text(
                      '${rows.length} eventos apresentados · máximo de $_limit por consulta',
                      style: GoogleFonts.spaceGrotesk(fontSize: 11, color: AppTheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 10),
                    ...rows.map(_eventCard),
                  ],
                ],
              ),
            ),
      ),
    );
  }

  Widget _header() => Row(
    children: [
      Container(
        width: 46, height: 46,
        decoration: BoxDecoration(
          color: AppTheme.primaryContainer.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.primaryContainer.withValues(alpha: .3)),
        ),
        child: const Icon(Icons.receipt_long_rounded, color: AppTheme.primaryContainer),
      ),
      const SizedBox(width: 13),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Registo de Eventos', style: GoogleFonts.spaceGrotesk(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.onSurface)),
        Text('Histórico técnico para diagnóstico e suporte', style: GoogleFonts.spaceGrotesk(fontSize: 11, color: AppTheme.onSurfaceVariant)),
      ])),
      IconButton(onPressed: _loading ? null : _load, tooltip: 'Actualizar', icon: const Icon(Icons.refresh_rounded, color: AppTheme.onSurfaceVariant)),
    ],
  );

  Widget _summary() => LayoutBuilder(builder: (context, constraints) {
    final wide = constraints.maxWidth > 620;
    final cards = [
      _metric('Eventos carregados', '${_rows.length}', Icons.receipt_long_rounded, AppTheme.primaryContainer),
      _metric('Avisos', '$_warnings', Icons.warning_amber_rounded, const Color(0xFFF2B84B)),
      _metric('Erros críticos', '$_errors', Icons.error_outline_rounded, const Color(0xFFE16A78)),
    ];
    return wide
        ? Row(children: [for (var i=0;i<cards.length;i++) Expanded(child: Padding(padding: EdgeInsets.only(right: i==2?0:10), child: cards[i]))])
        : Column(children: [for (final card in cards) Padding(padding: const EdgeInsets.only(bottom: 8), child: card)]);
  });

  Widget _metric(String label, String value, IconData icon, Color color) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: AppTheme.surfaceContainer, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.surfaceContainerHigh)),
    child: Row(children: [Icon(icon, color: color, size: 20), const SizedBox(width: 10), Expanded(child: Text(label, style: GoogleFonts.spaceGrotesk(fontSize: 11, color: AppTheme.onSurfaceVariant))), Text(value, style: GoogleFonts.spaceGrotesk(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.onSurface))]),
  );

  Widget _filters() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: AppTheme.surfaceContainer, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.surfaceContainerHigh)),
    child: Column(children: [
      TextField(
        controller: _searchCtrl,
        onChanged: (value) {
        setState(() {});
        if (RegExp(r'^[0-9a-fA-F]{12}$').hasMatch(value.trim()) ||
            RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F-]{27}$').hasMatch(value.trim())) {
          _load();
        }
      },
        style: GoogleFonts.spaceGrotesk(color: AppTheme.onSurface, fontSize: 12),
        decoration: InputDecoration(
          isDense: true,
          prefixIcon: const Icon(Icons.search_rounded, size: 19),
          hintText: 'Pesquisar evento, utilizador, sessão ou correlação',
          suffixIcon: _searchCtrl.text.isEmpty ? null : IconButton(onPressed: () => setState(_searchCtrl.clear), icon: const Icon(Icons.close_rounded, size: 18)),
          filled: true, fillColor: AppTheme.inputBackground,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide.none),
        ),
      ),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (context, c) {
        final width = c.maxWidth < 520 ? c.maxWidth : (c.maxWidth - 16) / 3;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          _dropdown('Período', _period, const {'1':'24 horas','7':'7 dias','30':'30 dias'}, width, (v) { setState(() => _period=v); _load(); }),
          _dropdown('Gravidade', _severity, const {'all':'Todas','debug':'Debug','info':'Info','warning':'Aviso','error':'Erro','critical':'Crítico'}, width, (v) => setState(() => _severity=v)),
          _dropdown('Categoria', _category, const {'all':'Todas','app':'App','auth':'Autenticação','navigation':'Navegação','profile':'Perfil','driver':'Motorista','trip':'Viagem','payment':'Pagamento','wallet':'Carteira','network':'Rede','verification':'Verificação','call':'Chamada','support':'Suporte','notification':'Notificação','system':'Sistema'}, width, (v) => setState(() => _category=v)),
        ]);
      }),
    ]),
  );

  Widget _dropdown(String label, String value, Map<String,String> options, double width, ValueChanged<String> onChanged) => SizedBox(
    width: width,
    child: DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true, filled: true, fillColor: AppTheme.inputBackground, border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide.none)),
      style: GoogleFonts.spaceGrotesk(fontSize: 11, color: AppTheme.onSurface),
      dropdownColor: AppTheme.surfaceContainerHigh,
      items: options.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))).toList(),
      onChanged: (v) { if (v != null) onChanged(v); },
    ),
  );

  Widget _eventCard(Map<String,dynamic> row) {
    final id = row['id']?.toString() ?? '';
    final expanded = _expanded.contains(id);
    final severity = row['severity']?.toString() ?? 'info';
    final color = switch (severity) {
      'critical' || 'error' => const Color(0xFFE16A78),
      'warning' => const Color(0xFFF2B84B),
      'debug' => AppTheme.onSurfaceVariant.withValues(alpha: .6),
      _ => const Color(0xFF65C49A),
    };
    final props = row['properties'] is Map ? Map<String,dynamic>.from(row['properties'] as Map) : <String,dynamic>{};
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(color: AppTheme.surfaceContainer, borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withValues(alpha: .24))),
      child: Column(children: [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() { if (expanded) { _expanded.remove(id); } else { _expanded.add(id); } }),
          child: Padding(padding: const EdgeInsets.all(13), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 8, height: 8, margin: const EdgeInsets.only(top: 5), decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 11),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(row['event_name']?.toString() ?? 'evento', style: GoogleFonts.spaceGrotesk(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.onSurface)),
              const SizedBox(height: 4),
              Wrap(spacing: 7, runSpacing: 4, children: [
                _tag(row['category']?.toString() ?? 'system'), _tag(severity), _tag(row['app_role']?.toString() ?? 'unknown'), _tag(row['platform']?.toString() ?? '?'),
              ]),
              const SizedBox(height: 5),
              Text('${_date(row['occurred_at'])}  ·  ${row['app_version'] ?? '?'} (${row['build_number'] ?? '?'})', style: GoogleFonts.spaceGrotesk(fontSize: 10, color: AppTheme.onSurfaceVariant)),
            ])),
            Icon(expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: AppTheme.onSurfaceVariant),
          ])),
        ),
        if (expanded) const Divider(height: 1, color: AppTheme.surfaceContainerHigh),
        if (expanded) Padding(padding: const EdgeInsets.fromLTRB(13, 10, 13, 13), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _copyableLine('Utilizador', row['user_id']?.toString()),
          _copyableLine('Sessão', row['session_id']?.toString()),
          _copyableLine('Correlação', row['correlation_id']?.toString()),
          const SizedBox(height: 7),
          Text('PROPRIEDADES TÉCNICAS', style: GoogleFonts.spaceGrotesk(fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: .8, color: AppTheme.onSurfaceVariant)),
          const SizedBox(height: 5),
          if (props.isEmpty) Text('Sem propriedades adicionais.', style: GoogleFonts.spaceGrotesk(fontSize: 11, color: AppTheme.onSurfaceVariant))
          else ...props.entries.map((e) => Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 125, child: Text(e.key, style: GoogleFonts.spaceGrotesk(fontSize: 10, color: AppTheme.onSurfaceVariant))), Expanded(child: SelectableText('${e.value}', style: GoogleFonts.spaceGrotesk(fontSize: 10, color: AppTheme.onSurface))) ]))),
        ])),
      ]),
    );
  }

  Widget _tag(String label) => Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3), decoration: BoxDecoration(color: AppTheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(5)), child: Text(label, style: GoogleFonts.spaceGrotesk(fontSize: 9, color: AppTheme.onSurfaceVariant)));

  Widget _copyableLine(String label, String? value) => Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(children: [SizedBox(width: 95, child: Text(label, style: GoogleFonts.spaceGrotesk(fontSize: 10, color: AppTheme.onSurfaceVariant))), Expanded(child: SelectableText(value ?? '—', style: GoogleFonts.spaceGrotesk(fontSize: 10, color: AppTheme.onSurface))), if (value != null && value.isNotEmpty) IconButton(visualDensity: VisualDensity.compact, constraints: const BoxConstraints.tightFor(width: 28, height: 28), tooltip: 'Copiar', onPressed: () => Clipboard.setData(ClipboardData(text: value)), icon: const Icon(Icons.copy_rounded, size: 13, color: AppTheme.onSurfaceVariant))]));

  Widget _message(String text) => Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: AppTheme.surfaceContainer, borderRadius: BorderRadius.circular(12)), child: Center(child: Column(children: [const Icon(Icons.manage_search_rounded, size: 32, color: AppTheme.onSurfaceVariant), const SizedBox(height: 10), Text(text, textAlign: TextAlign.center, style: GoogleFonts.spaceGrotesk(fontSize: 12, color: AppTheme.onSurfaceVariant)), const SizedBox(height: 10), TextButton(onPressed: _load, child: const Text('Tentar novamente'))])));

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return 'Data desconhecida';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(date.day)}/${two(date.month)}/${date.year} ${two(date.hour)}:${two(date.minute)}:${two(date.second)}';
  }
}
