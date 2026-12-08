import '../../features/settings/domain/app_settings.dart';
import 'victron_ble_client.dart';

/// Maps the paired Victron devices in [AppSettings] to scan targets.
extension VictronTargets on AppSettings {
  VictronTarget? get solarTarget => hasVictronDevice
      ? VictronTarget(
          mac: victronDeviceMac!,
          encryptionKey: victronEncryptionKey!,
        )
      : null;

  VictronTarget? get dcDcTarget => hasDcDcDevice
      ? VictronTarget(mac: dcDcDeviceMac!, encryptionKey: dcDcEncryptionKey!)
      : null;
}
