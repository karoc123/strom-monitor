import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/protocol/bms_basic_info.dart';
import '../providers/live_telemetry_provider.dart';

/// Advanced live view of the BMS state: MOSFET switches, active protections
/// and all temperature sensors.
class BmsStatusDialog extends ConsumerWidget {
  const BmsStatusDialog({super.key});

  static const Color _okColor = Color(0xFF10B981);
  static const Color _warnColor = Color(0xFFF59E0B);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(liveTelemetryProvider).value?.basicInfo;

    return AlertDialog(
      title: const Text('BMS Status'),
      content: info == null
          ? const Text('No telemetry available.')
          : SingleChildScrollView(child: _buildContent(context, info)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _buildContent(BuildContext context, BmsBasicInfo info) {
    final protections = info.activeProtections;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSwitchRow('Charging', info.chargeFetEnabled),
        _buildSwitchRow('Discharging', info.dischargeFetEnabled),
        const Divider(height: 24),
        _buildHeader(context, 'Protections'),
        if (protections.isEmpty)
          _buildRow(Icons.check_circle_outline, _okColor, 'None active')
        else
          for (final protection in protections)
            _buildRow(
              Icons.warning_amber_rounded,
              _warnColor,
              protection.label,
            ),
        const Divider(height: 24),
        _buildHeader(context, 'Temperature Sensors'),
        if (info.temperatures.isEmpty)
          const Text('--')
        else
          for (final (index, temp) in info.temperatures.indexed)
            _buildRow(
              Icons.thermostat,
              Theme.of(context).colorScheme.onSurfaceVariant,
              'Sensor ${index + 1}: ${temp.toStringAsFixed(1)} °C',
            ),
        const Divider(height: 24),
        Text('Cycles: ${info.cycleCount}'),
      ],
    );
  }

  Widget _buildHeader(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildSwitchRow(String label, bool enabled) {
    return _buildRow(
      enabled ? Icons.toggle_on : Icons.toggle_off,
      enabled ? _okColor : _warnColor,
      '$label: ${enabled ? 'enabled' : 'disabled'}',
    );
  }

  Widget _buildRow(IconData icon, Color color, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
