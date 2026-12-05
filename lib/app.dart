import 'package:material_ui/material_ui.dart';

import 'app_services.dart';
import 'data/pomo_database.dart';
import 'features/home/home_shell.dart';
import 'features/startup/startup_screens.dart';
import 'theme/pomo_theme.dart';
import 'widgets/ui_scale.dart';

class PomoApp extends StatefulWidget {
  const PomoApp({super.key, this.services});

  /// Ready-made services (tests). Without them the app opens its database.
  final AppServices? services;

  @override
  State<PomoApp> createState() => _PomoAppState();
}

class _PomoAppState extends State<PomoApp> {
  AppServices? _services;
  Object? _error;

  @override
  void initState() {
    super.initState();
    if (widget.services != null) {
      _use(widget.services!);
    } else {
      _open();
    }
  }

  Future<void> _open() async {
    setState(() => _error = null);
    try {
      final services = await AppServices.open();
      if (!mounted) {
        services.dispose();
        return;
      }
      setState(() => _use(services));
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _startOver() async {
    try {
      PomoDatabase.setAside(await AppServices.dataDirectory(), DateTime.now());
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
      return;
    }
    await _open();
  }

  void _use(AppServices services) {
    _services?.settings.removeListener(_onSettings);
    _services = services..settings.addListener(_onSettings);
  }

  /// The theme and the interface size follow the Settings screen.
  void _onSettings() => setState(() {});

  @override
  void dispose() {
    _services?.settings.removeListener(_onSettings);
    // Services passed in by a test belong to the test.
    if (widget.services == null) _services?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final services = _services;
    final error = _error;
    return MaterialApp(
      title: 'Pomo',
      debugShowCheckedModeBanner: false,
      theme: PomoTheme.light(),
      darkTheme: PomoTheme.dark(),
      themeMode: services?.settings.value.themeMode ?? ThemeMode.system,
      // Above the Navigator, so sheets and pushed pages can reach it and
      // grow with the interface size too.
      builder: (context, child) => services == null
          ? child!
          : AppScope(
              services: services,
              child: UiScale(
                percent: services.settings.value.uiScale,
                child: child!,
              ),
            ),
      home: services != null
          ? const HomeShell()
          : error != null
          ? StartupErrorScreen(
              locked: error is DatabaseLockedException,
              details: '$error',
              onRetry: _open,
              onStartOver: error is DatabaseLockedException ? _startOver : null,
            )
          : const BootScreen(),
    );
  }
}
