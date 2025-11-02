import 'package:flutter/material.dart';

import 'settings_entry.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(children: const [OverlaySettingsEntry()]),
    );
  }
}
