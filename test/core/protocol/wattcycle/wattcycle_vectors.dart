import 'dart:typed_data';

/// Converts a hex string to bytes.
Uint8List hexToBytes(String hex) {
  return Uint8List.fromList([
    for (int i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ]);
}

/// 0x8C response captured from a 4S 314 Ah Wattcycle battery at rest:
/// 13.32 V, 0 A, 66 %, 208.5 / 314.0 Ah, 4 temperature sensors.
final Uint8List analogFrame = hexToBytes(
  '7e000103008c0032040d030d020d020d02040b120b0b0b0b0b0c4000053408250c44'
  '00007aa8004200640000000000000000000000000000400031340d',
);

/// 0x8D response captured from the same battery (no protection active).
final Uint8List warningFrame = hexToBytes(
  '7e000103008d001a04000000000600000000000000000000000002000000000000'
  '00719f0d',
);

/// Data section of [analogFrame].
Uint8List get analogPayload => analogFrame.sublist(8, analogFrame.length - 3);

/// Data section of [warningFrame].
Uint8List get warningPayload =>
    warningFrame.sublist(8, warningFrame.length - 3);
