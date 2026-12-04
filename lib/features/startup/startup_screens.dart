import 'package:material_ui/material_ui.dart';

import '../../theme/pomo_theme.dart';
import '../timer/tomato_mascot.dart';

/// Shown for a moment while the encrypted database opens.
class BootScreen extends StatelessWidget {
  const BootScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Scaffold(
      backgroundColor: c.bgTop,
      body: const Center(child: TomatoMascot(size: 120)),
    );
  }
}

/// The database could not be opened.
///
/// [onStartOver] is offered only when the data file is locked (its key is
/// gone): the old file is set aside, still encrypted, and a new one starts.
class StartupErrorScreen extends StatelessWidget {
  const StartupErrorScreen({
    super.key,
    required this.locked,
    required this.details,
    required this.onRetry,
    this.onStartOver,
  });

  final bool locked;
  final String details;
  final VoidCallback onRetry;
  final VoidCallback? onStartOver;

  Future<void> _confirmStartOver(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bắt đầu lại với dữ liệu trống?'),
        content: const Text(
          'File dữ liệu cũ được cất sang một bên (vẫn mã hoá) và không mở '
          'được nữa nếu khoá đã mất. Task và lịch sử trên máy này sẽ bắt đầu '
          'lại từ đầu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Bắt đầu lại'),
          ),
        ],
      ),
    );
    if (ok == true) onStartOver?.call();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Scaffold(
      backgroundColor: c.bgTop,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(28),
              children: [
                const Center(child: TomatoMascot(size: 110, sad: true)),
                const SizedBox(height: 20),
                Text(
                  locked
                      ? 'Không mở được dữ liệu trên máy này'
                      : 'Không mở được dữ liệu',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  locked
                      ? 'Khoá giải mã của file dữ liệu không còn trong kho bảo '
                            'mật của máy (thường do xoá dữ liệu app, khôi phục '
                            'máy hoặc cài lại). Hãy thử lại trước; nếu vẫn lỗi, '
                            'bạn có thể bắt đầu lại với dữ liệu trống.'
                      : 'Hãy thử lại. Nếu vẫn lỗi, gửi dòng chi tiết bên dưới '
                            'để sửa.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: c.textSecondary),
                ),
                const SizedBox(height: 12),
                SelectableText(
                  details,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: c.textSecondary),
                ),
                const SizedBox(height: 24),
                FilledButton(onPressed: onRetry, child: const Text('Thử lại')),
                if (onStartOver != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => _confirmStartOver(context),
                    child: const Text('Bắt đầu lại với dữ liệu trống'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
