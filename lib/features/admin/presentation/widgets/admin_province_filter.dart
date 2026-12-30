import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:kupon_office_admin/app/theme/app_theme.dart';
import 'package:kupon_office_admin/core/auth/admin_access.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Filtro visual por província usado nas listas do painel admin.
///
/// Funcionários limitados a uma província no servidor veem apenas essa
/// província (a RLS já restringe os dados); para os restantes, o filtro
/// permite alternar entre todas as províncias.
class AdminProvinceFilter extends StatefulWidget {
  /// Id da província selecionada (`null` = todas).
  final String? value;

  /// Chamado com `(id, nome)`; ambos `null` quando "todas" é escolhido.
  final void Function(String? id, String? name) onChanged;

  final double? width;

  const AdminProvinceFilter({
    super.key,
    required this.value,
    required this.onChanged,
    this.width,
  });

  @override
  State<AdminProvinceFilter> createState() => _AdminProvinceFilterState();
}

class _AdminProvinceFilterState extends State<AdminProvinceFilter> {
  static Future<List<Map<String, String>>>? _cache;

  Future<List<Map<String, String>>> _load() {
    return _cache ??= Supabase.instance.client
        .from('provinces')
        .select('id, name')
        .order('name')
        .then(
          (rows) => (rows as List)
              .map(
                (r) => {
                  'id': r['id'].toString(),
                  'name': r['name'].toString(),
                },
              )
              .toList(),
        );
  }

  @override
  Widget build(BuildContext context) {
    final access = AdminAccess.instance;
    if (access.isProvinceScoped) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.location_on_outlined,
              size: 16,
              color: AppTheme.primaryContainer,
            ),
            const SizedBox(width: 6),
            Text(
              access.provinceName ?? 'A minha província',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.onSurface,
              ),
            ),
          ],
        ),
      );
    }

    return FutureBuilder<List<Map<String, String>>>(
      future: _load(),
      builder: (context, snap) {
        final provinces = snap.data ?? const <Map<String, String>>[];
        final selected = widget.value != null &&
                provinces.any((p) => p['id'] == widget.value)
            ? widget.value!
            : 'all';
        return SizedBox(
          width: widget.width ?? 220,
          child: DropdownButtonFormField<String>(
            initialValue: selected,
            isExpanded: true,
            dropdownColor: AppTheme.surfaceContainerHigh,
            style: GoogleFonts.spaceGrotesk(
              color: AppTheme.onSurface,
              fontSize: 12,
            ),
            decoration: InputDecoration(
              prefixIcon: const Icon(
                Icons.location_on_outlined,
                size: 18,
                color: AppTheme.onSurfaceVariant,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 8,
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
            ),
            items: [
              const DropdownMenuItem<String>(
                value: 'all',
                child: Text('Todas as províncias'),
              ),
              for (final p in provinces)
                DropdownMenuItem<String>(
                  value: p['id']!,
                  child: Text(p['name']!, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) {
              if (v == null) return;
              final id = v == 'all' ? null : v;
              final name = id == null
                  ? null
                  : provinces
                        .firstWhere(
                          (p) => p['id'] == id,
                          orElse: () => const {},
                        )['name'];
              widget.onChanged(id, name);
            },
          ),
        );
      },
    );
  }
}
