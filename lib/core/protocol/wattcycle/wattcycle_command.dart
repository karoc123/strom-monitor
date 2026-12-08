/// Constants of the Wattcycle (TDT) BMS protocol.
///
/// Request and response frames share one layout, all fields big-endian:
/// [head, version, address, function, error, command, len_hi, len_lo,
///  data(len), crc_hi, crc_lo, tail]
class WattcycleCommand {
  const WattcycleCommand._();

  /// Start of Frame delimiter.
  static const int startByte = 0x7E;

  /// End of Frame delimiter.
  static const int stopByte = 0x0D;

  /// Protocol version sent in requests.
  static const int requestVersion = 0x00;

  /// Bus address of the BMS.
  static const int deviceAddress = 0x01;

  /// Function code for read requests and successful read responses.
  static const int readFunction = 0x03;

  /// Number of bytes preceding the data section.
  static const int headerLength = 8;

  /// Frame bytes that are not data: header, CRC (2) and tail (1).
  static const int frameOverhead = 11;

  /// Command 0x8C: Read analog quantities (cells, temperatures, current,
  /// voltage, capacity, cycles, SoC).
  static const int readAnalogQuantity = 0x8C;

  /// Command 0x8D: Read warning info (protection registers, balancing).
  static const int readWarningInfo = 0x8D;

  /// Command 0x92: Read product info (firmware, manufacturer, serial).
  static const int readProductInfo = 0x92;
}
