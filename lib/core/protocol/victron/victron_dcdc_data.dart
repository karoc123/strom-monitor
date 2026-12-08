import 'victron_mppt_data.dart';

/// Reasons reported by a Victron device for its output being switched off.
///
/// The device reports a bit mask, so several reasons can be active at once.
enum VictronOffReason {
  noInputPower(0x001, 'No input power'),
  powerSwitch(0x002, 'Switched off (power switch)'),
  deviceSetting(0x004, 'Switched off (device setting)'),
  remoteInput(0x008, 'Remote input'),
  protectionActive(0x010, 'Protection active'),
  payAsYouGo(0x020, 'Pay-as-you-go: out of credit'),
  bms(0x040, 'BMS'),
  engineShutdown(0x080, 'Engine off'),
  analysingInputVoltage(0x100, 'Analysing input voltage');

  final int bit;
  final String label;
  const VictronOffReason(this.bit, this.label);

  /// Decodes the off-reason bit mask into the set of active reasons.
  static Set<VictronOffReason> fromMask(int mask) {
    return {
      for (final reason in VictronOffReason.values)
        if (mask & reason.bit != 0) reason,
    };
  }
}

/// Decoded telemetry of a Victron DC-DC charger (Orion-Tr Smart, Orion XS).
class VictronDcDcData {
  final VictronDeviceState deviceState;
  final VictronChargerError chargerError;

  /// Voltage on the input side (starter battery) in Volts.
  final double? inputVoltage;

  /// Voltage on the output side (house battery) in Volts. Not reported while
  /// the charger is off.
  final double? outputVoltage;

  /// Input current in Amperes. Only reported by the Orion XS.
  final double? inputCurrent;

  /// Output current in Amperes. Only reported by the Orion XS.
  final double? outputCurrent;

  final Set<VictronOffReason> offReasons;
  final DateTime timestamp;
  final int rawState;
  final int rawError;

  const VictronDcDcData({
    required this.deviceState,
    required this.chargerError,
    this.inputVoltage,
    this.outputVoltage,
    this.inputCurrent,
    this.outputCurrent,
    this.offReasons = const {},
    required this.timestamp,
    required this.rawState,
    required this.rawError,
  });

  /// Whether the charger currently delivers power to its output.
  bool get isActive => isActiveState(rawState);

  bool get hasError => chargerError != VictronChargerError.noError;

  /// Output power in Watts, if the device reports its output current.
  double? get outputPower {
    final voltage = outputVoltage;
    final current = outputCurrent;
    if (voltage == null || current == null) return null;
    return voltage * current;
  }

  /// Whether the raw device state code means the charger delivers power.
  static bool isActiveState(int? rawState) {
    if (rawState == null) return false;
    final state = VictronDeviceState.fromCode(rawState);
    return state.isCharging || state == VictronDeviceState.powerSupply;
  }

  @override
  String toString() =>
      'VictronDcDcData(state: ${deviceState.displayName}, '
      'in: ${inputVoltage}V, out: ${outputVoltage}V / ${outputCurrent}A)';
}
