import 'package:material_ui/material_ui.dart';

import 'features/timer/timer_screen.dart';
import 'theme/pomo_theme.dart';

class PomoApp extends StatelessWidget {
  const PomoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pomo',
      debugShowCheckedModeBanner: false,
      theme: PomoTheme.light(),
      darkTheme: PomoTheme.dark(),
      home: const HomeScreen(),
    );
  }
}
