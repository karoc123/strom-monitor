/// Protection or fault condition reported by a BMS, independent of the
/// wire protocol.
enum BmsProtection {
  cellOvervoltage('Cell overvoltage'),
  cellUndervoltage('Cell undervoltage'),
  packOvervoltage('Pack overvoltage'),
  packUndervoltage('Pack undervoltage'),
  chargeVoltageHigh('Charge voltage too high'),
  chargeOvercurrent('Charge overcurrent'),
  dischargeOvercurrent('Discharge overcurrent'),
  shortCircuit('Short circuit'),
  hardwareProtection('Hardware protection'),
  chargeOvertemperature('Too hot to charge'),
  chargeUndertemperature('Too cold to charge'),
  dischargeOvertemperature('Too hot to discharge'),
  dischargeUndertemperature('Too cold to discharge'),
  mosfetOvertemperature('MOSFET overtemperature'),
  ambientOvertemperature('Ambient temperature too high'),
  ambientUndertemperature('Ambient temperature too low'),
  frontEndFault('Measurement IC fault'),
  softwareLock('MOSFETs locked by software'),
  cellFault('Cell fault'),
  chargeMosfetFault('Charge MOSFET fault'),
  dischargeMosfetFault('Discharge MOSFET fault'),
  temperatureSensorFault('Temperature sensor fault');

  const BmsProtection(this.label);

  /// Human readable description.
  final String label;

  /// Returns the entries of [bits] (index = bit position) set in [mask].
  static Set<BmsProtection> fromBits(int mask, List<BmsProtection> bits) {
    return {
      for (int i = 0; i < bits.length; i++)
        if ((mask & (1 << i)) != 0) bits[i],
    };
  }
}
