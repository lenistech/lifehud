import 'package:flutter/material.dart';

import '../../overlay/presentation/overlay_settings_sheet.dart';

class OverlaySettingsEntry extends StatelessWidget {
  const OverlaySettingsEntry({super.key});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.display_settings_outlined),
      title: const Text('Overlay preferences'),
      subtitle: const Text('Adjust placement, opacity, and hover activation'),
      onTap: () => showOverlaySettingsSheet(context),
    );
  }
}
