import 'package:material_ui/material_ui.dart';

/// App settings (left of the timer).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: Text('Cài đặt')));
}
