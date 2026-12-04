import 'package:material_ui/material_ui.dart';

/// Statistics (below the timer).
class SummaryScreen extends StatelessWidget {
  const SummaryScreen({
    super.key,
    required this.onClose,
    required this.onPull,
    required this.onRelease,
  });

  final VoidCallback onClose;
  final ValueChanged<double> onPull;
  final ValueChanged<double> onRelease;

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: Text('Thống kê')));
}
