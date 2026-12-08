import 'bms_protection.dart';

/// Protocol-independent basic telemetry of a battery management system.
class BmsBasicInfo {
  final double voltage; // Total pack voltage in Volts
  final double current; // Current in Amperes (>0 charging, <0 discharging)
  final double power; // Calculated power in Watts (voltage * current)
  final double remainingCapacityAh; // Remaining capacity in Ah
  final double nominalCapacityAh; // Nominal capacity in Ah
  final int cycleCount; // Lifetime charge cycle count
  final int soc; // State of charge in % (0 - 100)
  final bool chargeFetEnabled; // Whether charging FET is closed/enabled
  final bool dischargeFetEnabled; // Whether discharging FET is closed/enabled
  final int cellCount; // Number of battery cells in pack
  final List<double> temperatures; // Temperature sensor readings in °C
  final double? tempBms; // BMS temp in °C
  final double? tempCells; // Cells temp in °C
  final int protectionStatus; // Raw, protocol specific protection bitmask
  final Set<BmsProtection> activeProtections; // Decoded protections
  final int balanceStatusLow; // Balance status bitmask (cells 1-16)
  final int balanceStatusHigh; // Balance status bitmask (cells 17-32)
  final int softwareVersion; // Software version

  const BmsBasicInfo({
    required this.voltage,
    required this.current,
    required this.power,
    required this.remainingCapacityAh,
    required this.nominalCapacityAh,
    required this.cycleCount,
    required this.soc,
    required this.chargeFetEnabled,
    required this.dischargeFetEnabled,
    required this.cellCount,
    required this.temperatures,
    this.tempBms,
    this.tempCells,
    required this.protectionStatus,
    this.activeProtections = const {},
    required this.balanceStatusLow,
    required this.balanceStatusHigh,
    required this.softwareVersion,
  });

  bool get isCharging => current > 0.05;
  bool get isDischarging => current < -0.05;
  bool get isStandby => !isCharging && !isDischarging;

  @override
  String toString() =>
      'BmsBasicInfo(voltage: ${voltage}V, current: ${current}A, power: ${power}W, soc: $soc%)';
}
