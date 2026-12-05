import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../services/app_blocker.dart';
import '../../theme/pomo_theme.dart';
import 'blocker_controller.dart';

/// Samsung: how to switch on Pomo's blocker, with the live status. The
/// status refreshes when the user comes back from the system settings.
Future<void> showBlockerSetup(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.pomo.bgBottom,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => const _BlockerSetupSheet(),
  );
}

/// "Đã bật", "Chưa bật"... for the Settings row.
String blockerStatusText(BlockerStatus status) {
  if (status.ready) return 'Đã bật · sẵn sàng chặn';
  if (status.allowed) return 'Đã bật nhưng chưa chạy · chạm để xem';
  return 'Chưa bật · chạm để xem cách bật';
}

class _BlockerSetupSheet extends StatelessWidget {
  const _BlockerSetupSheet();

  @override
  Widget build(BuildContext context) {
    final blocker = AppScope.of(context).blocker;
    final c = context.pomo;
    return ListenableBuilder(
      listenable: blocker,
      builder: (context, _) {
        final status = blocker.status;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Bật chặn app',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                _StatusCard(status: status),
                const SizedBox(height: 8),
                _Step(
                  number: 1,
                  title: 'Bật dịch vụ Trợ năng của Pomo',
                  body:
                      'Chạm “Mở Trợ năng”, chọn Ứng dụng đã cài đặt (hoặc '
                      'Dịch vụ đã cài đặt), chọn “Pomo: chặn app khi tập '
                      'trung” rồi bật lên.',
                  action: 'Mở Trợ năng',
                  onAction: blocker.openAccessibilitySettings,
                  done: status.allowed,
                ),
                if (status.restricted && !status.allowed)
                  _Step(
                    number: 2,
                    title: 'Nếu thấy “Cài đặt bị hạn chế”',
                    body:
                        'Android chặn quyền này với app không cài từ Play '
                        'Store. Mở Thông tin ứng dụng, chạm nút ba chấm ở '
                        'góc trên bên phải, chọn “Cho phép cài đặt bị hạn '
                        'chế”, rồi làm lại bước 1.',
                    action: 'Mở thông tin ứng dụng',
                    onAction: blocker.openAppInfo,
                  ),
                _Step(
                  number: status.restricted && !status.allowed ? 3 : 2,
                  title: 'Để Samsung không tắt Pomo',
                  body:
                      'Thông tin ứng dụng > Pin > Không hạn chế. Nếu Pomo '
                      'nằm trong “Ứng dụng ngủ”, bỏ ra và thêm vào “Ứng '
                      'dụng không bao giờ ngủ” (Chăm sóc thiết bị > Pin > '
                      'Giới hạn sử dụng nền).',
                  action: 'Mở thông tin ứng dụng',
                  onAction: blocker.openAppInfo,
                ),
                const SizedBox(height: 16),
                const _Privacy(),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status});

  final BlockerStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final ready = status.ready;
    final text = switch (status) {
      BlockerStatus(ready: true) =>
        'Đã bật. Pomo sẽ chặn các app trong danh sách khi bạn tập trung.',
      BlockerStatus(allowed: true) =>
        'Đã bật nhưng dịch vụ chưa chạy. Thử tắt rồi bật lại trong Trợ '
            'năng, và cho Pomo dùng pin không hạn chế.',
      _ => 'Chưa bật. Làm theo các bước dưới đây (chỉ một lần).',
    };
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(
                ready ? Icons.check_circle_rounded : Icons.info_rounded,
                color: ready ? c.buttonPrimary : c.textSecondary,
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
    this.done = false,
  });

  final int number;
  final String title;
  final String body;
  final String action;
  final Future<void> Function() onAction;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: CircleAvatar(
              radius: 14,
              backgroundColor: done
                  ? c.buttonPrimary
                  : c.textSecondary.withValues(alpha: 0.16),
              foregroundColor: done ? c.onButtonPrimary : c.textPrimary,
              child: done
                  ? const Icon(Icons.check_rounded, size: 18)
                  : Text(
                      '$number',
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  done ? '$title (xong)' : title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                    color: c.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: onAction, child: Text(action)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Privacy extends StatelessWidget {
  const _Privacy();

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.lock_rounded, size: 18, color: c.textSecondary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Pomo chỉ biết tên app vừa mở để so với danh sách chặn. Không '
            'đọc nội dung màn hình, không lưu lịch sử app, không dùng '
            'Internet.',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              height: 1.35,
              color: c.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

/// Short words for how much is on the list.
String blockListSummary(BlockerController blocker) {
  final list = blocker.list;
  if (list.isEmpty) return 'Chưa chọn app nào';
  return [
    if (list.apps.isNotEmpty) '${list.apps.length} app',
    if (list.keywords.isNotEmpty) '${list.keywords.length} từ khoá',
  ].join(' · ');
}
