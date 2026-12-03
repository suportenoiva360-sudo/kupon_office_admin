import 'package:flutter_test/flutter_test.dart';
import 'package:kupon_office_admin/features/admin/application/sos_alert_merge.dart';

void main() {
  group('mergeSosAlert', () {
    test('SOS de motorista usa o perfil do motorista', () {
      final merged = mergeSosAlert(
        alert: {
          'id': 'a1',
          'driver_id': 'd1',
          'user_id': 'u1',
          'phone': '923000000',
          'status': 'active',
        },
        driver: {'id': 'd1', 'user_id': 'u1', 'vehicle_plate': 'LD-00-AA'},
        driverUser: {
          'id': 'u1',
          'name': 'João',
          'phone': '924111111',
          'photo_url': 'https://x/joao.png',
        },
        alertUser: {'id': 'u1', 'name': 'João', 'phone': '924111111'},
      );

      final person = merged['person'] as SosAlertPerson;
      expect(person.isDriver, isTrue);
      expect(person.name, 'João');
      expect(person.phone, '924111111');
      expect(person.photoUrl, 'https://x/joao.png');
      expect((merged['drivers'] as Map<String, dynamic>)['id'], 'd1');
    });

    test('SOS de passageiro (driver_id nulo) não é descartado', () {
      final merged = mergeSosAlert(
        alert: {
          'id': 'a2',
          'driver_id': null,
          'user_id': 'p1',
          'phone': '923000000',
          'status': 'active',
        },
        driver: null,
        driverUser: null,
        alertUser: {
          'id': 'p1',
          'name': 'Maria',
          'phone': '923222222',
          'photo_url': null,
        },
      );

      final person = merged['person'] as SosAlertPerson;
      expect(merged['id'], 'a2');
      expect(person.isDriver, isFalse);
      expect(person.name, 'Maria');
      expect(person.phone, '923222222');
      expect(person.photoUrl, isNull);
      expect(merged['drivers'], isNull);
    });

    test('sem perfil usa o telefone do alerta e o rótulo do tipo', () {
      final merged = mergeSosAlert(
        alert: {
          'id': 'a3',
          'driver_id': null,
          'user_id': 'desconhecido',
          'phone': '925555555',
        },
        alertUser: null,
      );

      final person = merged['person'] as SosAlertPerson;
      expect(person.isDriver, isFalse);
      expect(person.name, 'Passageiro');
      expect(person.phone, '925555555');
    });

    test('SOS de motorista sem perfil carregado usa fallback Motorista', () {
      final merged = mergeSosAlert(
        alert: {'id': 'a4', 'driver_id': 'd4'},
        driver: {'id': 'd4', 'user_id': 'u4'},
        driverUser: null,
      );

      final person = merged['person'] as SosAlertPerson;
      expect(person.isDriver, isTrue);
      expect(person.name, 'Motorista');
      expect(person.phone, '–');
    });

    test('nome em branco não aparece na UI', () {
      final merged = mergeSosAlert(
        alert: {'id': 'a5', 'driver_id': null},
        alertUser: {'name': '   ', 'phone': '  '},
      );

      final person = merged['person'] as SosAlertPerson;
      expect(person.name, 'Passageiro');
      expect(person.phone, '–');
    });
  });
}
