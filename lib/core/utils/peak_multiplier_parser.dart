/// Interpreta multiplicadores introduzidos no formato decimal português
/// (1,5) ou internacional (1.5). Valores inválidos/menores que 1 são rejeitados.
double? parsePeakMultiplier(String input) {
  final normalized = input.trim().replaceAll(',', '.');
  if (normalized.isEmpty) return null;
  final value = double.tryParse(normalized);
  if (value == null || !value.isFinite || value < 1.0) return null;
  return value;
}
