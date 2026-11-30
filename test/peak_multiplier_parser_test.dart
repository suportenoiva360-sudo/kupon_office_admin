import 'package:flutter_test/flutter_test.dart';
import 'package:kupon_office_admin/core/utils/peak_multiplier_parser.dart';

void main() {
  group('parsePeakMultiplier', () {
    test('aceita vírgula decimal usada em português', () {
      expect(parsePeakMultiplier('1,5'), 1.5);
    });

    test('aceita ponto decimal', () {
      expect(parsePeakMultiplier('1.75'), 1.75);
    });

    test('remove espaços exteriores', () {
      expect(parsePeakMultiplier('  1,30  '), 1.3);
    });

    test('rejeita valor vazio ou não numérico', () {
      expect(parsePeakMultiplier(''), isNull);
      expect(parsePeakMultiplier('abc'), isNull);
      expect(parsePeakMultiplier('1,2,3'), isNull);
    });

    test('rejeita valores inferiores a 1 e não finitos', () {
      expect(parsePeakMultiplier('0,9'), isNull);
      expect(parsePeakMultiplier('NaN'), isNull);
      expect(parsePeakMultiplier('Infinity'), isNull);
    });
  });
}
