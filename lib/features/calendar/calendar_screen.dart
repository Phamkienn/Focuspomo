import 'package:material_ui/material_ui.dart';

/// Sessions on a day or week timeline (right of the timer).
class CalendarScreen extends StatelessWidget {
  const CalendarScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: Text('Lịch')));
}
