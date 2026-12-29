/*
FWI State
  File Location: lib/risk/fire/fwi_state.dart

Codigos al cierre de un dia. Guardar uno por ubicacion.
*/
import 'fwi_calculator.dart';

class FwiState {
  final DateTime day;
  final FwiMoistureCodes codes;
  final int accumulatedDays;

  const FwiState({
    required this.day,
    required this.codes,
    required this.accumulatedDays,
  });

  Map<String, dynamic> toJson() => {
        'day': day.toIso8601String(),
        'ffmc': codes.ffmc,
        'dmc': codes.dmc,
        'dc': codes.dc,
        'accumulatedDays': accumulatedDays,
      };

  factory FwiState.fromJson(Map<String, dynamic> json) => FwiState(
        day: DateTime.parse(json['day'] as String),
        codes: FwiMoistureCodes(
          ffmc: (json['ffmc'] as num).toDouble(),
          dmc: (json['dmc'] as num).toDouble(),
          dc: (json['dc'] as num).toDouble(),
        ),
        accumulatedDays: json['accumulatedDays'] as int,
      );
}