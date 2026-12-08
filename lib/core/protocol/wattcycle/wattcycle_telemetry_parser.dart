import 'dart:typed_data';

import '../bms_protection.dart';

/// Parsed analog quantities from Wattcycle command 0x8C.
class WattcycleAnalogData {
  final List<double> cellVoltages; // Cell voltages in Volts
  final List<double> temperatures; // [MOSFET, PCB, cell sensors...] in °C
  final double voltage; // Total pack voltage in Volts
  final double current; // Current in Amperes (>0 charging, <0 discharging)
  final double remainingCapacityAh;
  final double fullCapacityAh;
  final int cycleCount;
  final int soc; // State of charge in % (0 - 100)

  const WattcycleAnalogData({
    required this.cellVoltages,
    required this.temperatures,
    required this.voltage,
    required this.current,
    required this.remainingCapacityAh,
    required this.fullCapacityAh,
    required this.cycleCount,
    required this.soc,
  });
}

/// Parsed warning info from Wattcycle command 0x8D.
class WattcycleWarningInfo {
  /// Protection flags: cell/pack over- and undervoltage, overcurrent.
  final int statusRegister1;

  /// Protection flags: charge/discharge/MOSFET/ambient temperature.
  final int statusRegister2;

  /// Switch states (bit 1: charge MOSFET, bit 2: discharge MOSFET).
  final int statusRegister3;

  /// Fault flags: cell, charge MOSFET, discharge MOSFET, temperature sensor.
  final int statusRegister5;

  /// Balancing bitmask (bit 0 = cell 1).
  final int balanceStatus;

  const WattcycleWarningInfo({
    required this.statusRegister1,
    required this.statusRegister2,
    required this.statusRegister3,
    required this.statusRegister5,
    required this.balanceStatus,
  });

  bool get chargeFetEnabled => (statusRegister3 & 0x02) != 0;
  bool get dischargeFetEnabled => (statusRegister3 & 0x04) != 0;

  /// Combined protection bitmask (register 1 in the high byte).
  int get protectionStatus => (statusRegister1 << 8) | statusRegister2;

  static const List<BmsProtection> _register1Bits = [
    BmsProtection.cellOvervoltage,
    BmsProtection.cellUndervoltage,
    BmsProtection.packOvervoltage,
    BmsProtection.packUndervoltage,
    BmsProtection.chargeOvercurrent,
    BmsProtection.dischargeOvercurrent,
    BmsProtection.hardwareProtection,
    BmsProtection.chargeVoltageHigh,
  ];

  static const List<BmsProtection> _register2Bits = [
    BmsProtection.chargeOvertemperature,
    BmsProtection.dischargeOvertemperature,
    BmsProtection.chargeUndertemperature,
    BmsProtection.dischargeUndertemperature,
    BmsProtection.mosfetOvertemperature,
    BmsProtection.ambientOvertemperature,
    BmsProtection.ambientUndertemperature,
  ];

  static const List<BmsProtection> _register5Bits = [
    BmsProtection.cellFault,
    BmsProtection.chargeMosfetFault,
    BmsProtection.dischargeMosfetFault,
    BmsProtection.temperatureSensorFault,
  ];

  /// Protections and faults currently reported by the BMS.
  Set<BmsProtection> get activeProtections => {
    ...BmsProtection.fromBits(statusRegister1, _register1Bits),
    ...BmsProtection.fromBits(statusRegister2, _register2Bits),
    ...BmsProtection.fromBits(statusRegister5, _register5Bits),
  };
}

/// Parser for Wattcycle protocol response payloads.
class WattcycleTelemetryParser {
  const WattcycleTelemetryParser._();

  /// Temperatures are transmitted in 0.1 Kelvin.
  static const int _kelvinOffset = 2730;

  /// Parses the payload of a 0x8C Analog Quantity response frame.
  ///
  /// Layout: cellCount(1), cells(2 each, mV), tempCount(1), temps(2 each,
  /// 0.1 K), current(2), voltage(2, 10 mV), remaining(2, 0.1 Ah),
  /// full(2, 0.1 Ah), cycles(2), design capacity(2), SoC(2).
  static WattcycleAnalogData? parseAnalogQuantity(Uint8List payload) {
    if (payload.isEmpty) return null;
    final byteData = ByteData.sublistView(payload);

    final cellCount = payload[0];
    int offset = 1;
    if (payload.length < offset + cellCount * 2 + 1) return null;

    final cellVoltages = <double>[];
    for (int i = 0; i < cellCount; i++) {
      cellVoltages.add(byteData.getUint16(offset, Endian.big) / 1000.0);
      offset += 2;
    }

    final tempCount = payload[offset];
    offset += 1;
    if (payload.length < offset + tempCount * 2 + 14) return null;

    final temperatures = <double>[];
    for (int i = 0; i < tempCount; i++) {
      final raw = byteData.getUint16(offset, Endian.big);
      temperatures.add((raw - _kelvinOffset) / 10.0);
      offset += 2;
    }

    return WattcycleAnalogData(
      cellVoltages: cellVoltages,
      temperatures: temperatures,
      current: _parseCurrent(payload[offset], payload[offset + 1]),
      voltage: byteData.getUint16(offset + 2, Endian.big) / 100.0,
      remainingCapacityAh: byteData.getUint16(offset + 4, Endian.big) / 10.0,
      fullCapacityAh: byteData.getUint16(offset + 6, Endian.big) / 10.0,
      cycleCount: byteData.getUint16(offset + 8, Endian.big),
      soc: byteData.getUint16(offset + 12, Endian.big).clamp(0, 100),
    );
  }

  /// Decodes the sign-magnitude current field.
  ///
  /// Bit 15: negative (discharging), bit 14: value is in 0.1 A units,
  /// bits 13-0: magnitude.
  static double _parseCurrent(int high, int low) {
    final magnitude = ((high & 0x3F) << 8) | low;
    final amperes = (high & 0x40) != 0 ? magnitude / 10.0 : magnitude * 1.0;
    return (high & 0x80) != 0 ? -amperes : amperes;
  }

  /// Parses the payload of a 0x8D Warning Info response frame.
  ///
  /// Layout: cellCount(1), cell states(1 each), tempCount(1), temp states
  /// (1 each), charge current state, voltage state, discharge current state,
  /// battery mode, status registers 1-3, reserved, status register 5,
  /// reserved(2), warning registers 1-2, balancing bytes (LSB first).
  static WattcycleWarningInfo? parseWarningInfo(Uint8List payload) {
    if (payload.isEmpty) return null;

    final cellCount = payload[0];
    int offset = 1 + cellCount;
    if (payload.length < offset + 1) return null;

    final tempCount = payload[offset];
    offset += 1 + tempCount;

    final balanceBytes = (cellCount + 7) ~/ 8;
    if (payload.length < offset + 13 + balanceBytes) return null;

    int balanceStatus = 0;
    for (int i = 0; i < balanceBytes; i++) {
      balanceStatus |= payload[offset + 13 + i] << (8 * i);
    }

    return WattcycleWarningInfo(
      statusRegister1: payload[offset + 4],
      statusRegister2: payload[offset + 5],
      statusRegister3: payload[offset + 6],
      statusRegister5: payload[offset + 8],
      balanceStatus: balanceStatus,
    );
  }
}
