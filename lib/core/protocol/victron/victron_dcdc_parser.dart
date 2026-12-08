import 'dart:typed_data';

import 'victron_advertisement.dart';
import 'victron_dcdc_data.dart';
import 'victron_mppt_data.dart';

/// Parser for the Instant Readout records of Victron DC-DC chargers.
///
/// Two record layouts exist: the documented DC-DC converter record of the
/// Orion-Tr Smart (voltages only) and the Orion XS record, which additionally
/// carries input and output current.
class VictronDcDcParser {
  const VictronDcDcParser._();

  static const int recordTypeDcDcConverter = 0x04;
  static const int recordTypeOrionXs = 0x0F;

  static const int _dcDcPayloadLength = 10;
  static const int _orionXsPayloadLength = 14;
  static const int _notAvailable8 = 0xFF;
  static const int _notAvailableU16 = 0xFFFF;
  static const int _notAvailableS16 = 0x7FFF;

  /// Whether [recordType] is one of the supported DC-DC charger records.
  static bool isDcDcRecordType(int? recordType) =>
      recordType == recordTypeDcDcConverter || recordType == recordTypeOrionXs;

  /// Decrypts and parses a DC-DC charger advertisement.
  ///
  /// Returns `null` if the advertisement is not a DC-DC charger record or
  /// cannot be decrypted with [encryptionKeyHex].
  static VictronDcDcData? parseAdvertisement({
    required Map<int, List<int>> manufacturerData,
    required String encryptionKeyHex,
    DateTime? timestamp,
  }) {
    final recordType = VictronAdvertisement.recordTypeOf(manufacturerData);
    if (!isDcDcRecordType(recordType)) return null;

    final record = VictronAdvertisement.decrypt(
      manufacturerData: manufacturerData,
      encryptionKeyHex: encryptionKeyHex,
    );
    if (record == null) return null;

    return record.recordType == recordTypeOrionXs
        ? parseOrionXsPayload(record.payload, timestamp: timestamp)
        : parseDcDcConverterPayload(record.payload, timestamp: timestamp);
  }

  /// Parses the decrypted payload of an Orion-Tr Smart (record type 0x04):
  /// state, error, input voltage (u16, 0.01 V), output voltage (s16, 0.01 V),
  /// off reason (u32).
  static VictronDcDcData? parseDcDcConverterPayload(
    Uint8List decrypted, {
    DateTime? timestamp,
  }) {
    if (decrypted.length < _dcDcPayloadLength) return null;
    final data = ByteData.sublistView(decrypted);

    final rawInputV = data.getUint16(2, Endian.little);
    final rawOutputV = data.getInt16(4, Endian.little);

    return _build(
      rawState: decrypted[0],
      rawError: decrypted[1],
      inputVoltage: rawInputV == _notAvailableU16 ? null : rawInputV / 100,
      outputVoltage: rawOutputV == _notAvailableS16 ? null : rawOutputV / 100,
      offReasonMask: data.getUint32(6, Endian.little),
      timestamp: timestamp,
    );
  }

  /// Parses the decrypted payload of an Orion XS (record type 0x0F): state,
  /// error, output voltage (u16, 0.01 V), output current (u16, 0.1 A), input
  /// voltage (u16, 0.01 V), input current (u16, 0.1 A), off reason (u32).
  static VictronDcDcData? parseOrionXsPayload(
    Uint8List decrypted, {
    DateTime? timestamp,
  }) {
    if (decrypted.length < _orionXsPayloadLength) return null;
    final data = ByteData.sublistView(decrypted);

    double? scaled(int offset, double divisor) {
      final raw = data.getUint16(offset, Endian.little);
      return raw == _notAvailableU16 ? null : raw / divisor;
    }

    return _build(
      rawState: decrypted[0],
      rawError: decrypted[1],
      outputVoltage: scaled(2, 100),
      outputCurrent: scaled(4, 10),
      inputVoltage: scaled(6, 100),
      inputCurrent: scaled(8, 10),
      offReasonMask: data.getUint32(10, Endian.little),
      timestamp: timestamp,
    );
  }

  static VictronDcDcData _build({
    required int rawState,
    required int rawError,
    required int offReasonMask,
    double? inputVoltage,
    double? outputVoltage,
    double? inputCurrent,
    double? outputCurrent,
    DateTime? timestamp,
  }) {
    return VictronDcDcData(
      deviceState: VictronDeviceState.fromCode(rawState),
      chargerError: rawError == _notAvailable8
          ? VictronChargerError.noError
          : VictronChargerError.fromCode(rawError),
      inputVoltage: inputVoltage,
      outputVoltage: outputVoltage,
      inputCurrent: inputCurrent,
      outputCurrent: outputCurrent,
      offReasons: VictronOffReason.fromMask(offReasonMask),
      timestamp: timestamp ?? DateTime.now(),
      rawState: rawState,
      rawError: rawError,
    );
  }
}
