import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/overlay_providers.dart';
import '../domain/overlay_settings.dart';

Future<void> showOverlaySettingsSheet(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => const _OverlaySettingsSheet(),
  );
}

class _OverlaySettingsSheet extends ConsumerStatefulWidget {
  const _OverlaySettingsSheet();

  @override
  ConsumerState<_OverlaySettingsSheet> createState() =>
      _OverlaySettingsSheetState();
}

class _OverlaySettingsSheetState extends ConsumerState<_OverlaySettingsSheet> {
  late OverlaySettings _settings;
  bool _loaded = false;

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(overlaySettingsProvider);
    settingsAsync.when(
      data: (settings) {
        if (!_loaded) {
          _settings = settings;
          _loaded = true;
        }
      },
      loading: () => _settings = OverlaySettings.defaultSettings,
      error: (_, __) => _settings = OverlaySettings.defaultSettings,
    );

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: 24 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Overlay Settings',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            _buildCornerChooser(context),
            const SizedBox(height: 16),
            _buildHoverSlider(context),
            const SizedBox(height: 16),
            _buildOpacityControls(context),
            const SizedBox(height: 16),
            _buildMaxTasksField(context),
            const SizedBox(height: 24),
            Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () async {
                    final controller = ref.read(
                      overlaySettingsControllerProvider,
                    );
                    await controller.save(_settings);
                    if (!context.mounted) return;
                    Navigator.of(context).pop();
                  },
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCornerChooser(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Corner placement',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              Wrap(
                spacing: 12,
                children: OverlayCorner.values
                    .map(
                      (corner) => ChoiceChip(
                        label: Text(_labelForCorner(corner)),
                        selected: _settings.corner == corner,
                        onSelected: (_) {
                          setState(
                            () =>
                                _settings = _settings.copyWith(corner: corner),
                          );
                        },
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHoverSlider(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Hover activation delay (${_settings.hoverActivation.inSeconds}s)',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        Slider(
          value: _settings.hoverActivation.inSeconds.toDouble(),
          min: 0,
          max: 10,
          divisions: 10,
          onChanged: (value) {
            setState(() {
              _settings = _settings.copyWith(
                hoverActivation: Duration(seconds: value.round()),
              );
            });
          },
        ),
      ],
    );
  }

  Widget _buildOpacityControls(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Opacity', style: Theme.of(context).textTheme.labelLarge),
        Row(
          children: [
            Expanded(
              child: _OpacitySlider(
                label: 'Inactive',
                value: _settings.inactiveOpacity,
                onChanged: (value) => setState(
                  () => _settings = _settings.copyWith(inactiveOpacity: value),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _OpacitySlider(
                label: 'Active',
                value: _settings.activeOpacity,
                onChanged: (value) => setState(
                  () => _settings = _settings.copyWith(activeOpacity: value),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMaxTasksField(BuildContext context) {
    return TextField(
      decoration: const InputDecoration(
        labelText: 'Max visible tasks',
        helperText: 'How many tasks appear in the overlay',
      ),
      keyboardType: TextInputType.number,
      controller: TextEditingController(
        text: _settings.maxVisibleTasks.toString(),
      ),
      onSubmitted: (value) {
        final parsed = int.tryParse(value);
        if (parsed != null) {
          setState(
            () => _settings = _settings.copyWith(
              maxVisibleTasks: parsed.clamp(1, 20),
            ),
          );
        }
      },
    );
  }

  String _labelForCorner(OverlayCorner corner) {
    switch (corner) {
      case OverlayCorner.topLeft:
        return 'Top Left';
      case OverlayCorner.topRight:
        return 'Top Right';
    }
  }
}

class _OpacitySlider extends StatelessWidget {
  const _OpacitySlider({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label),
        Slider(
          value: value,
          min: 0,
          max: 1,
          divisions: 10,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
