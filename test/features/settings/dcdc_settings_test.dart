import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_battery_monitor/core/ble/victron_targets.dart';
import 'package:jbd_battery_monitor/features/settings/data/settings_repository.dart';
import 'package:jbd_battery_monitor/features/settings/domain/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const mac = 'AA:BB:CC:00:00:01';
  const key = '00112233445566778899aabbccddeeff';

  group('DC-DC charger settings', () {
    test('persists and removes the paired DC-DC charger', () async {
      SharedPreferences.setMockInitialValues({});
      final repository = await SettingsRepository.create();

      expect(repository.loadSettings().hasDcDcDevice, isFalse);

      await repository.saveDcDcDevice(
        mac: mac,
        name: 'Orion Test',
        encryptionKey: key,
      );
      final saved = repository.loadSettings();
      expect(saved.hasDcDcDevice, isTrue);
      expect(saved.dcDcDeviceMac, equals(mac));
      expect(saved.dcDcDeviceName, equals('Orion Test'));
      expect(saved.dcDcEncryptionKey, equals(key));
      expect(saved.hasVictronDevice, isFalse);

      await repository.removeDcDcDevice();
      expect(repository.loadSettings().hasDcDcDevice, isFalse);
    });

    test('copyWith clears only the DC-DC charger', () {
      const settings = AppSettings(
        victronDeviceMac: 'AA:BB:CC:00:00:02',
        victronEncryptionKey: key,
        dcDcDeviceMac: mac,
        dcDcEncryptionKey: key,
      );

      final cleared = settings.copyWith(clearDcDcDevice: true);

      expect(cleared.hasDcDcDevice, isFalse);
      expect(cleared.hasVictronDevice, isTrue);
    });

    test('maps paired devices to scan targets', () {
      const settings = AppSettings(dcDcDeviceMac: mac, dcDcEncryptionKey: key);

      expect(settings.solarTarget, isNull);
      expect(settings.dcDcTarget!.encryptionKey, equals(key));
      expect(settings.dcDcTarget!.matches(mac.toLowerCase()), isTrue);
      expect(settings.dcDcTarget!.matches('AA:BB:CC:00:00:02'), isFalse);
    });
  });
}
