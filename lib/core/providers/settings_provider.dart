import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/data/settings_repository.dart';
import '../../features/settings/domain/app_settings.dart';

final sharedPreferencesRepositoryProvider = Provider<SettingsRepository>((ref) {
  throw UnimplementedError(
    'Initialize sharedPreferencesRepositoryProvider in main()',
  );
});

class SettingsNotifier extends Notifier<AppSettings> {
  SettingsRepository get _repository =>
      ref.read(sharedPreferencesRepositoryProvider);

  @override
  AppSettings build() {
    return _repository.loadSettings();
  }

  Future<void> setTargetDevice({
    required String mac,
    required String name,
  }) async {
    await _repository.saveTargetDevice(mac: mac, name: name);
    state = state.copyWith(targetDeviceMac: mac, targetDeviceName: name);
  }

  Future<void> removeTargetDevice() async {
    await _repository.removeTargetDevice();
    state = state.copyWith(clearBmsDevice: true);
  }

  Future<void> setVictronDevice({
    required String mac,
    required String name,
    required String encryptionKey,
  }) async {
    await _repository.saveVictronDevice(
      mac: mac,
      name: name,
      encryptionKey: encryptionKey,
    );
    state = state.copyWith(
      victronDeviceMac: mac,
      victronDeviceName: name,
      victronEncryptionKey: encryptionKey,
    );
  }

  Future<void> removeVictronDevice() async {
    await _repository.removeVictronDevice();
    state = state.copyWith(clearVictronDevice: true);
  }

  Future<void> setDcDcDevice({
    required String mac,
    required String name,
    required String encryptionKey,
  }) async {
    await _repository.saveDcDcDevice(
      mac: mac,
      name: name,
      encryptionKey: encryptionKey,
    );
    state = state.copyWith(
      dcDcDeviceMac: mac,
      dcDcDeviceName: name,
      dcDcEncryptionKey: encryptionKey,
    );
  }

  Future<void> removeDcDcDevice() async {
    await _repository.removeDcDcDevice();
    state = state.copyWith(clearDcDcDevice: true);
  }

  Future<void> setBackgroundInterval(int minutes) async {
    await _repository.saveBackgroundInterval(minutes);
    state = state.copyWith(backgroundIntervalMinutes: minutes);
  }

  Future<void> setForegroundWriteInterval(int seconds) async {
    await _repository.saveForegroundWriteInterval(seconds);
    state = state.copyWith(foregroundWriteIntervalSeconds: seconds);
  }

  Future<void> setAutoPruneDays(int days) async {
    await _repository.saveAutoPruneDays(days);
    state = state.copyWith(autoPruneDays: days);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);
