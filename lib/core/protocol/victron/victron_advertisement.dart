import 'dart:typed_data';

import 'victron_crypto.dart';

/// Decrypted Victron BLE Instant Readout record.
class VictronRecord {
  /// Record type from the advertisement header (e.g. 0x01 solar charger).
  final int recordType;

  /// Decrypted, record-type specific payload.
  final Uint8List payload;

  const VictronRecord({required this.recordType, required this.payload});
}

/// Envelope handling shared by all Victron Instant Readout advertisements.
///
/// Manufacturer data layout: prefix (0x10), 3 bytes model info, record type,
/// 16-bit nonce (LE), first key byte, then the AES-CTR encrypted payload.
class VictronAdvertisement {
  const VictronAdvertisement._();

  static const int manufacturerId = 0x02E1; // 737
  static const int prefixByte = 0x10;
  static const int headerLength = 8;

  /// Returns the record type of an Instant Readout advertisement, or `null`
  /// if [manufacturerData] does not contain one.
  static int? recordTypeOf(Map<int, List<int>> manufacturerData) {
    final bytes = manufacturerData[manufacturerId];
    if (bytes == null || bytes.length < headerLength) return null;
    if (bytes[0] != prefixByte) return null;
    return bytes[4];
  }

  /// Validates and decrypts an Instant Readout advertisement.
  ///
  /// Returns `null` if the data is not an Instant Readout advertisement, the
  /// key is malformed or it does not belong to the advertising device.
  static VictronRecord? decrypt({
    required Map<int, List<int>> manufacturerData,
    required String encryptionKeyHex,
  }) {
    final keyBytes = VictronCrypto.parseHexKey(encryptionKeyHex);
    if (keyBytes == null) return null;

    final recordType = recordTypeOf(manufacturerData);
    if (recordType == null) return null;

    final rawBytes = manufacturerData[manufacturerId]!;
    if (rawBytes.length <= headerLength) return null;

    // Byte 7 must equal the first byte of the encryption key.
    if (rawBytes[7] != keyBytes[0]) return null;

    final nonce = rawBytes[5] | (rawBytes[6] << 8);

    try {
      final payload = VictronCrypto.decryptPayload(
        key: keyBytes,
        nonce: nonce,
        encryptedData: Uint8List.fromList(rawBytes.sublist(headerLength)),
      );
      return VictronRecord(recordType: recordType, payload: payload);
    } catch (_) {
      return null;
    }
  }
}
