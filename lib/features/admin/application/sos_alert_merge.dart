import 'package:flutter/foundation.dart';

/// Junta um alerta SOS com os dados de quem o acionou.
///
/// Um alerta pode vir de um motorista (`driver_id` preenchido) ou de um
/// passageiro (`driver_id` nulo). Neste último caso não existe linha em
/// `drivers`, por isso o nome tem de ser lido de `users` através de `user_id`.
///
/// [driver] é a linha de `drivers` (pode ser nula), [driverUser] o perfil do
/// motorista e [alertUser] o perfil do utilizador que acionou o SOS. O motorista
/// tem prioridade para que os alertas antigos de motorista continuem iguais.
@immutable
class SosAlertPerson {
  final String name;
  final String phone;
  final String? photoUrl;
  final bool isDriver;

  const SosAlertPerson({
    required this.name,
    required this.phone,
    required this.isDriver,
    this.photoUrl,
  });

  /// Constrói a pessoa a partir das linhas já carregadas.
  factory SosAlertPerson.resolve({
    required Map<String, dynamic> alert,
    Map<String, dynamic>? driver,
    Map<String, dynamic>? driverUser,
    Map<String, dynamic>? alertUser,
  }) {
    final isDriver = driver != null;
    final person = driverUser ?? alertUser ?? const <String, dynamic>{};

    return SosAlertPerson(
      name: (person['name'] as String?)?.trim().isNotEmpty == true
          ? (person['name'] as String).trim()
          : (isDriver ? 'Motorista' : 'Passageiro'),
      phone: (person['phone'] as String?)?.trim().isNotEmpty == true
          ? (person['phone'] as String).trim()
          : (alert['phone'] as String?)?.trim().isNotEmpty == true
          ? (alert['phone'] as String).trim()
          : '–',
      photoUrl: (person['photo_url'] as String?)?.trim().isNotEmpty == true
          ? (person['photo_url'] as String).trim()
          : null,
      isDriver: isDriver,
    );
  }
}

/// Cria o mapa que a UI consome, sem depender de joins do PostgREST.
///
/// Devolve o alerta original acrescentado de `person` (o objeto
/// [SosAlertPerson]) e de campos de apresentação. Manter o alerta original
/// permite continuar a usar `id`, `status`, `latitude`, etc.
Map<String, dynamic> mergeSosAlert({
  required Map<String, dynamic> alert,
  Map<String, dynamic>? driver,
  Map<String, dynamic>? driverUser,
  Map<String, dynamic>? alertUser,
}) {
  final person = SosAlertPerson.resolve(
    alert: alert,
    driver: driver,
    driverUser: driverUser,
    alertUser: alertUser,
  );

  final merged = <String, dynamic>{...alert, 'person': person};
  if (driver != null) {
    merged['drivers'] = <String, dynamic>{
      ...driver,
      if (driverUser != null) 'users': driverUser,
    };
  }
  return merged;
}
