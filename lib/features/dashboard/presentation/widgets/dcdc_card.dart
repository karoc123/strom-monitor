import 'package:flutter/material.dart';

import '../../../../core/protocol/victron/victron_dcdc_data.dart';
import '../../../../core/protocol/victron/victron_mppt_data.dart';

/// Compact card showing the live state of a Victron DC-DC charger
/// (Orion-Tr Smart, Orion XS).
///
/// While charging it shows the voltage on both sides of the charger; while
/// off it collapses to the reason it is off and the starter battery voltage.
class DcDcCard extends StatelessWidget {
  static const Color accentColor = Color(0xFF06B6D4);

  final VictronDcDcData? data;
  final String? deviceName;

  const DcDcCard({super.key, required this.data, this.deviceName});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = this.data;
    final isActive = data?.isActive ?? false;

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.bolt,
                  color: isActive ? accentColor : Colors.grey,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    deviceName ?? 'DC-DC Charger',
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _buildStateChip(data),
              ],
            ),
            if (data != null) ...[
              const SizedBox(height: 12),
              isActive
                  ? _buildActiveBody(data, theme)
                  : _buildIdleBody(data, theme),
              if (data.hasError) ...[
                const SizedBox(height: 10),
                _buildErrorAlert(data.chargerError),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStateChip(VictronDcDcData? data) {
    final color = data == null ? Colors.grey : _stateColor(data);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        data?.deviceState.displayName ?? 'Waiting...',
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildActiveBody(VictronDcDcData data, ThemeData theme) {
    final outputCurrent = data.outputCurrent;
    final outputPower = data.outputPower;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _buildVoltage('Starter', data.inputVoltage, theme)),
            const Icon(Icons.arrow_forward, color: accentColor, size: 20),
            Expanded(
              child: _buildVoltage(
                'House',
                data.outputVoltage,
                theme,
                alignEnd: true,
              ),
            ),
          ],
        ),
        if (outputCurrent != null) ...[
          const SizedBox(height: 8),
          Text(
            [
              '${outputCurrent.toStringAsFixed(1)} A',
              if (outputPower != null) '${outputPower.toStringAsFixed(0)} W',
            ].join(' · '),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: accentColor,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildIdleBody(VictronDcDcData data, ThemeData theme) {
    final mutedStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final inputVoltage = data.inputVoltage;

    return Row(
      children: [
        Expanded(
          child: Text(
            data.offReasons.map((r) => r.label).join(' · '),
            style: mutedStyle,
          ),
        ),
        if (inputVoltage != null)
          Text(
            'Starter ${inputVoltage.toStringAsFixed(2)} V',
            style: mutedStyle?.copyWith(fontWeight: FontWeight.bold),
          ),
      ],
    );
  }

  Widget _buildVoltage(
    String label,
    double? voltage,
    ThemeData theme, {
    bool alignEnd = false,
  }) {
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          voltage != null ? '${voltage.toStringAsFixed(2)} V' : '-- V',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildErrorAlert(VictronChargerError error) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 16),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              error.description,
              style: const TextStyle(
                color: Colors.red,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _stateColor(VictronDcDcData data) {
    if (data.hasError || data.deviceState == VictronDeviceState.fault) {
      return const Color(0xFFEF4444);
    }
    return data.isActive ? const Color(0xFF10B981) : Colors.grey;
  }
}
