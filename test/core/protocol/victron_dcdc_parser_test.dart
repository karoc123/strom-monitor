import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_battery_monitor/core/protocol/victron/victron_crypto.dart';
import 'package:jbd_battery_monitor/core/protocol/victron/victron_dcdc_data.dart';
import 'package:jbd_battery_monitor/core/protocol/victron/victron_dcdc_parser.dart';
import 'package:jbd_battery_monitor/core/protocol/victron/victron_mppt_data.dart';

void main() {
  const testKeyHex = 'aabbccddeeff00112233445566778899';
  final keyBytes = VictronCrypto.parseHexKey(testKeyHex)!;

  Uint8List bytesFromHex(String hex) => Uint8List.fromList([
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ]);

  /// Builds an Instant Readout advertisement around [payload]. AES-CTR is
  /// symmetric, so decrypting the plain payload encrypts it.
  Map<int, List<int>> buildAdvertisement({
    required int recordType,
    required Uint8List payload,
    int nonce = 0x1234,
    int? keyCheckByte,
  }) {
    final encrypted = VictronCrypto.decryptPayload(
      key: keyBytes,
      nonce: nonce,
      encryptedData: payload,
    );
    return {
      0x02E1: [
        0x10, 0x00, 0xC0, 0xA3, // prefix and model info
        recordType,
        nonce & 0xFF, nonce >> 8,
        keyCheckByte ?? keyBytes[0],
        ...encrypted,
      ],
    };
  }

  // Orion-Tr Smart, charging in bulk: 14.21 V in, 13.85 V out.
  final chargingPayload = Uint8List.fromList([
    0x03, 0x00, // bulk, no error
    0x8D, 0x05, // input 1421 -> 14.21 V
    0x69, 0x05, // output 1385 -> 13.85 V
    0x00, 0x00, 0x00, 0x00, // no off reason
  ]);

  // Orion XS, absorption: 14.20 V / 32.5 A out, 13.90 V / 34.1 A in.
  final orionXsPayload = Uint8List.fromList([
    0x04, 0x00, // absorption, no error
    0x8C, 0x05, // output 1420 -> 14.20 V
    0x45, 0x01, // output 325 -> 32.5 A
    0x6E, 0x05, // input 1390 -> 13.90 V
    0x55, 0x01, // input 341 -> 34.1 A
    0x00, 0x00, 0x00, 0x00, // no off reason
  ]);

  group('Orion-Tr Smart record (0x04)', () {
    test('parses a payload captured from a real Orion Smart 12V/12V-18A', () {
      // Decrypted payload published in the victron-ble test suite.
      final data = VictronDcDcParser.parseDcDcConverterPayload(
        bytesFromHex('00002305ff7f80000000cbdd494cc5d1'),
      );

      expect(data, isNotNull);
      expect(data!.deviceState, VictronDeviceState.off);
      expect(data.chargerError, VictronChargerError.noError);
      expect(data.inputVoltage, closeTo(13.15, 0.001));
      expect(data.outputVoltage, isNull);
      expect(data.inputCurrent, isNull);
      expect(data.outputCurrent, isNull);
      expect(data.outputPower, isNull);
      expect(data.offReasons, {VictronOffReason.engineShutdown});
      expect(data.isActive, isFalse);
      expect(data.hasError, isFalse);
    });

    test('parses a charging payload', () {
      final data = VictronDcDcParser.parseDcDcConverterPayload(
        chargingPayload,
      )!;

      expect(data.deviceState, VictronDeviceState.bulk);
      expect(data.inputVoltage, closeTo(14.21, 0.001));
      expect(data.outputVoltage, closeTo(13.85, 0.001));
      expect(data.offReasons, isEmpty);
      expect(data.isActive, isTrue);
    });

    test('treats power supply mode as active', () {
      final payload = Uint8List.fromList(chargingPayload)..[0] = 11;
      final data = VictronDcDcParser.parseDcDcConverterPayload(payload)!;

      expect(data.deviceState, VictronDeviceState.powerSupply);
      expect(data.isActive, isTrue);
    });

    test('decodes combined off reasons and charger errors', () {
      final payload = Uint8List.fromList([
        0x00, 0x11, // off, error 17 (charger temperature too high)
        0xFF, 0xFF, // input voltage not available
        0xFF, 0x7F, // output voltage not available
        0x89, 0x00, 0x00, 0x00, // engine off + remote input + no input power
      ]);
      final data = VictronDcDcParser.parseDcDcConverterPayload(payload)!;

      expect(data.inputVoltage, isNull);
      expect(data.outputVoltage, isNull);
      expect(data.chargerError, VictronChargerError.chargerTemperatureHigh);
      expect(data.hasError, isTrue);
      expect(data.offReasons, {
        VictronOffReason.noInputPower,
        VictronOffReason.remoteInput,
        VictronOffReason.engineShutdown,
      });
    });

    test('treats a not-available error code as no error', () {
      final payload = Uint8List.fromList(chargingPayload)..[1] = 0xFF;
      final data = VictronDcDcParser.parseDcDcConverterPayload(payload)!;

      expect(data.hasError, isFalse);
    });

    test('rejects a truncated payload', () {
      expect(
        VictronDcDcParser.parseDcDcConverterPayload(
          chargingPayload.sublist(0, 9),
        ),
        isNull,
      );
    });
  });

  group('Orion XS record (0x0F)', () {
    test('parses voltages and currents', () {
      final data = VictronDcDcParser.parseOrionXsPayload(orionXsPayload)!;

      expect(data.deviceState, VictronDeviceState.absorption);
      expect(data.outputVoltage, closeTo(14.20, 0.001));
      expect(data.outputCurrent, closeTo(32.5, 0.001));
      expect(data.inputVoltage, closeTo(13.90, 0.001));
      expect(data.inputCurrent, closeTo(34.1, 0.001));
      expect(data.outputPower, closeTo(461.5, 0.001));
      expect(data.isActive, isTrue);
    });

    test('maps not-available values to null', () {
      final payload = Uint8List.fromList([
        0x00, 0x00,
        0xFF, 0xFF, 0xFF, 0xFF, // output voltage / current
        0x23, 0x05, // input 13.15 V
        0xFF, 0xFF, // input current
        0x80, 0x00, 0x00, 0x00, // engine off
      ]);
      final data = VictronDcDcParser.parseOrionXsPayload(payload)!;

      expect(data.outputVoltage, isNull);
      expect(data.outputCurrent, isNull);
      expect(data.inputCurrent, isNull);
      expect(data.inputVoltage, closeTo(13.15, 0.001));
      expect(data.offReasons, {VictronOffReason.engineShutdown});
    });

    test('rejects a truncated payload', () {
      expect(
        VictronDcDcParser.parseOrionXsPayload(orionXsPayload.sublist(0, 13)),
        isNull,
      );
    });
  });

  group('parseAdvertisement', () {
    test('decrypts and parses an Orion-Tr Smart advertisement', () {
      final data = VictronDcDcParser.parseAdvertisement(
        manufacturerData: buildAdvertisement(
          recordType: VictronDcDcParser.recordTypeDcDcConverter,
          payload: chargingPayload,
        ),
        encryptionKeyHex: testKeyHex,
      );

      expect(data, isNotNull);
      expect(data!.inputVoltage, closeTo(14.21, 0.001));
      expect(data.outputVoltage, closeTo(13.85, 0.001));
      expect(data.outputCurrent, isNull);
    });

    test('selects the Orion XS layout by record type', () {
      final data = VictronDcDcParser.parseAdvertisement(
        manufacturerData: buildAdvertisement(
          recordType: VictronDcDcParser.recordTypeOrionXs,
          payload: orionXsPayload,
        ),
        encryptionKeyHex: testKeyHex,
      );

      expect(data, isNotNull);
      expect(data!.outputCurrent, closeTo(32.5, 0.001));
      expect(data.inputVoltage, closeTo(13.90, 0.001));
    });

    test('rejects other record types such as the solar charger', () {
      final data = VictronDcDcParser.parseAdvertisement(
        manufacturerData: buildAdvertisement(
          recordType: 0x01,
          payload: chargingPayload,
        ),
        encryptionKeyHex: testKeyHex,
      );

      expect(data, isNull);
    });

    test('rejects an advertisement encrypted with another key', () {
      final data = VictronDcDcParser.parseAdvertisement(
        manufacturerData: buildAdvertisement(
          recordType: VictronDcDcParser.recordTypeDcDcConverter,
          payload: chargingPayload,
          keyCheckByte: 0x00,
        ),
        encryptionKeyHex: testKeyHex,
      );

      expect(data, isNull);
    });

    test('rejects malformed keys and foreign manufacturer data', () {
      final advertisement = buildAdvertisement(
        recordType: VictronDcDcParser.recordTypeDcDcConverter,
        payload: chargingPayload,
      );

      expect(
        VictronDcDcParser.parseAdvertisement(
          manufacturerData: advertisement,
          encryptionKeyHex: 'not-a-key',
        ),
        isNull,
      );
      expect(
        VictronDcDcParser.parseAdvertisement(
          manufacturerData: {0x004C: advertisement[0x02E1]!},
          encryptionKeyHex: testKeyHex,
        ),
        isNull,
      );
    });
  });
}
