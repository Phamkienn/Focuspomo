import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../core/formats.dart';
import '../../theme/pomo_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/grouped.dart';
import 'notion_controller.dart';

/// Opens the Notion screen (Settings > Notion).
Future<void> openNotion(BuildContext context) =>
    Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => const NotionScreen()));

/// "Đã kết nối · sync 08:15" for the Settings row.
String notionStatusText(NotionController notion) {
  if (!notion.connected) return 'Chưa kết nối · chạm để cài';
  if (notion.syncing) return 'Đang đồng bộ…';
  if (notion.problem != null) return 'Có lỗi · chạm để xem';
  final at = notion.syncedAt;
  return at == null
      ? 'Đã kết nối'
      : 'Đã kết nối · sync lúc ${hourMinute(at.toLocal())}';
}

/// Notion's Developer portal, where a connection and its API token are
/// made. Written without a scheme: the app holds no web address but
/// Notion's API (tool/check_network.sh).
const developerPortal = 'app.notion.com/developers/connections';

/// Connect this device to the Notion Schedule, see what it synced, or
/// disconnect it.
class NotionScreen extends StatelessWidget {
  const NotionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final notion = AppScope.of(context).notion;
    return Scaffold(
      backgroundColor: c.grouped,
      appBar: AppBar(
        backgroundColor: c.grouped,
        foregroundColor: c.textPrimary,
        title: const Text(
          'Notion Schedule',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: ListenableBuilder(
        listenable: notion,
        builder: (context, _) => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: notion.connected
                ? _Connected(notion: notion)
                : _Setup(notion: notion),
          ),
        ),
      ),
    );
  }
}

// Not connected ------------------------------------------------------------------

class _Setup extends StatefulWidget {
  const _Setup({required this.notion});

  final NotionController notion;

  @override
  State<_Setup> createState() => _SetupState();
}

class _SetupState extends State<_Setup> {
  final _token = TextEditingController();
  bool _show = false;
  bool _busy = false;
  String? _error;
  ConnectCheck? _check;

  @override
  void dispose() {
    _token.clear();
    _token.dispose();
    super.dispose();
  }

  Future<void> _run({String? sourceId}) async {
    final token = NotionController.cleanToken(_token.text);
    if (token == null) {
      setState(() {
        _error =
            'Chưa giống API token. Chép cả ô API token trong tab '
            'Configuration của connection (không có dấu cách).';
        _check = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final check = await widget.notion.check(token, sourceId: sourceId);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _check = check;
      _error = check.error?.message;
    });
  }

  Future<void> _connect(ConnectCheck check) async {
    final token = NotionController.cleanToken(_token.text);
    if (token == null) return;
    setState(() => _busy = true);
    _token.clear();
    await widget.notion.connect(token, check);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final check = _check;
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        const _Intro(),
        const GroupTitle('Cài trên máy này (một lần)'),
        GroupCard(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Step(
                  number: 1,
                  title: 'Tạo connection cho máy này',
                  body:
                      'Mở $developerPortal bằng trình duyệt (Chrome, Safari, '
                      'Edge; đừng dùng app Notion) và đăng nhập Notion. '
                      'Tab Developer connections > New connection. Đặt tên theo '
                      'máy, ví dụ “Pomo · Samsung”. Authentication method: '
                      'API token > Create connection. Chỉ chủ workspace '
                      '(Workspace Owner) mới tạo được.',
                  trailing: TextButton.icon(
                    onPressed: () {
                      Clipboard.setData(
                        const ClipboardData(text: developerPortal),
                      );
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          const SnackBar(content: Text('Đã chép địa chỉ')),
                        );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('Chép địa chỉ'),
                  ),
                ),
                const _Step(
                  number: 2,
                  title: 'Chỉ cho quyền cần thiết',
                  body:
                      'Tab Configuration, phần Capabilities: bật Read content, '
                      'Update content và Insert content (để ghi phiên vào '
                      'Focus Log); tắt các quyền comment; User information '
                      'chọn “No user information”.',
                ),
                const _Step(
                  number: 3,
                  title: 'Chỉ cho thấy Schedule và Focus Log',
                  body:
                      'Tab Content access > Edit access > chọn đúng 2 database '
                      'Schedule và Focus Log (Focus Log giúp cà chua, thống kê '
                      'và lịch giống nhau trên mọi máy; không có cũng được). '
                      'Đừng chọn trang cha chứa chúng: như thế connection thấy '
                      'cả các trang khác.',
                ),
                const _Step(
                  number: 4,
                  title: 'Dán API token vào đây',
                  body:
                      'Tab Configuration > API token > chép, rồi dán vào ô dưới. '
                      'Bước 1–3 làm trên máy tính cho nhanh; bước này thì mở lại '
                      'trang ở bước 1 bằng trình duyệt của chính máy này. Token '
                      'chỉ lưu trong kho bảo mật của máy, không nằm trong file '
                      'hay bản sao lưu nào của app. Đừng gửi token qua chat hay '
                      'email, và đừng dùng Personal access token (loại đó thấy '
                      'toàn bộ Notion của bạn).',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _token,
                  obscureText: !_show,
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  keyboardType: TextInputType.visiblePassword,
                  autofillHints: const [],
                  onSubmitted: (_) => _run(),
                  decoration: InputDecoration(
                    labelText: 'API token của connection',
                    hintText: 'Dán API token',
                    errorText: _error,
                    errorMaxLines: 3,
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: _show ? 'Ẩn token' : 'Hiện token',
                      icon: Icon(
                        _show
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                      ),
                      onPressed: () => setState(() => _show = !_show),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _run,
                    icon: _busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.fact_check_rounded),
                    label: const Text('Kiểm tra'),
                  ),
                ),
              ],
            ),
          ],
        ),
        if (check != null && check.error == null) ...[
          const GroupTitle('Kết quả kiểm tra'),
          if (check.mustChoose)
            _ChooseSource(
              check: check,
              onChosen: (id) => _run(sourceId: id),
            )
          else if (check.chosen == null)
            const _Message(
              ok: false,
              text:
                  'Connection chưa thấy database nào. Làm lại bước 3 '
                  '(Content access > Edit access > chọn Schedule và Focus '
                  'Log).',
            )
          else
            _CheckResult(
              check: check,
              busy: _busy,
              onConnect: () => _connect(check),
            ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Text(
            'Chỉ kết nối tới api.notion.com qua HTTPS. Không có server '
            'riêng, không quảng cáo hay theo dõi.',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: c.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Text(
        'Pomo đọc các buổi học trong database Schedule, gợi ý chia cycle, '
        'và khi xong thì tick to-do và đổi Status. Mỗi phiên tập trung được '
        'ghi thành một dòng trong Focus Log để các máy giống nhau. App không '
        'bao giờ xoá, đổi tên hay tạo dòng trong Schedule.',
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: c.textPrimary,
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
    this.trailing,
  });

  final int number;
  final String title;
  final String body;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: CircleAvatar(
              radius: 13,
              backgroundColor: c.textSecondary.withValues(alpha: 0.16),
              foregroundColor: c.textPrimary,
              child: Text(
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
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: c.textSecondary,
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChooseSource extends StatelessWidget {
  const _ChooseSource({required this.check, required this.onChosen});

  final ConnectCheck check;
  final ValueChanged<String> onChosen;

  @override
  Widget build(BuildContext context) {
    return GroupCard(
      children: [
        const GroupRow(
          icon: Icons.help_outline_rounded,
          title: 'Connection thấy nhiều database',
          subtitle: 'Chọn database Schedule',
        ),
        for (final source in check.sources)
          GroupRow(
            icon: Icons.table_chart_outlined,
            title: source.name,
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => onChosen(source.id),
          ),
      ],
    );
  }
}

class _CheckResult extends StatelessWidget {
  const _CheckResult({
    required this.check,
    required this.busy,
    required this.onConnect,
  });

  final ConnectCheck check;
  final bool busy;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final schema = check.schema!;
    final access = check.access;
    final clean = access?.clean ?? true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupCard(
          children: [
            GroupRow(
              icon: Icons.table_chart_rounded,
              title: check.chosen!.name,
              subtitle: access == null
                  ? null
                  : '${access.schedulePages} dòng trong database',
            ),
            if (schema.ok)
              const GroupRow(
                icon: Icons.check_circle_rounded,
                title: 'Cấu trúc đúng',
                subtitle: 'Task name · Due date · Status · Task type',
              )
            else
              for (final problem in schema.problems)
                _Message(ok: false, text: problem, inCard: true),
            if (check.log == null)
              const GroupRow(
                icon: Icons.devices_rounded,
                title: 'Chưa thấy Focus Log',
                subtitle:
                    'Không bắt buộc. Thêm Focus Log ở bước 3 để cà chua và '
                    'thống kê giống nhau trên mọi máy',
              )
            else if (check.log!.ok)
              const GroupRow(
                icon: Icons.devices_rounded,
                title: 'Focus Log đúng cấu trúc',
                subtitle: 'Phiên tập trung sẽ đồng bộ giữa các máy',
              )
            else
              for (final problem in check.log!.problems)
                _Message(ok: false, text: problem, inCard: true),
            if (access != null)
              if (clean)
                GroupRow(
                  icon: Icons.verified_user_rounded,
                  title: 'Quyền vừa đủ',
                  subtitle: access.summary,
                )
              else
                _Message(
                  ok: false,
                  inCard: true,
                  text:
                      '${access.summary} '
                      '${access.otherPageTitles.isEmpty ? '' : 'Ví dụ: ${access.otherPageTitles.join(', ')}. '}'
                      'Nên bỏ Connect ở các trang đó (hoặc ở trang cha) và '
                      'chỉ Connect database Schedule (và Focus Log), rồi '
                      'Kiểm tra lại.',
                ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: busy || !check.canConnect ? null : onConnect,
              style: clean
                  ? null
                  : FilledButton.styleFrom(
                      backgroundColor: PomoTokens.today,
                      foregroundColor: Colors.white,
                    ),
              icon: const Icon(Icons.link_rounded),
              label: Text(clean ? 'Kết nối' : 'Vẫn kết nối'),
            ),
          ),
        ),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.ok, required this.text, this.inCard = false});

  final bool ok;
  final String text;
  final bool inCard;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final row = Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              ok ? Icons.check_circle_rounded : Icons.error_rounded,
              color: ok ? c.buttonPrimary : PomoTokens.today,
              size: 22,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: ok ? c.textPrimary : PomoTokens.today,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return inCard ? row : GroupCard(children: [row]);
  }
}

// Connected ----------------------------------------------------------------------

class _Connected extends StatelessWidget {
  const _Connected({required this.notion});

  final NotionController notion;

  Future<void> _disconnect(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ngắt kết nối Notion?'),
        content: const Text(
          'Token bị xoá khỏi máy này và app thôi đọc Schedule. Lịch sử tập '
          'trung vẫn giữ nguyên. Nếu không dùng nữa, hãy xoá luôn '
          'connection của máy này trong Developer portal của Notion.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Huỷ'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Ngắt kết nối'),
          ),
        ],
      ),
    );
    if (ok ?? false) await notion.disconnect();
  }

  String _logStatus() {
    final link = notion.link!;
    if (!link.logSync) return 'Tắt: phiên chỉ nằm trên máy này';
    if (!notion.logLinked) return 'Chưa thấy database Focus Log';
    final unsent = notion.logUnsent;
    return unsent > 0
        ? 'Focus Log · $unsent phiên chờ gửi'
        : 'Focus Log · cà chua, thống kê và lịch giống nhau trên mọi máy';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final link = notion.link!;
    final at = notion.syncedAt;
    final problem = notion.problem;
    final warning = link.warning;
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        const GroupTitle('Đang kết nối'),
        GroupCard(
          children: [
            GroupRow(
              icon: Icons.table_chart_rounded,
              title: link.name,
              subtitle: notion.syncing
                  ? 'Đang đồng bộ…'
                  : at == null
                  ? 'Chưa đồng bộ'
                  : 'Sync lần cuối: ${dayMonth(at.toLocal())} '
                        '${hourMinute(at.toLocal())}'
                        '${notion.pending > 0 ? ' · ${notion.pending} thay đổi chờ gửi' : ''}',
              trailing: IconButton(
                tooltip: 'Đồng bộ ngay',
                icon: const Icon(Icons.sync_rounded),
                onPressed: notion.syncing
                    ? null
                    : () => notion.sync(force: true),
              ),
            ),
            if (problem != null)
              _Message(ok: false, text: problem, inCard: true),
            if (warning != null)
              _Message(
                ok: false,
                inCard: true,
                text:
                    '$warning Chỉ nên Connect đúng Schedule và Focus Log. Sửa '
                    'trong Notion rồi ngắt kết nối và kết nối lại để kiểm '
                    'tra lại.',
              ),
          ],
        ),
        const GroupTitle('Ghi ngược'),
        GroupCard(
          children: [
            MergeSemantics(
              child: GroupRow(
                icon: Icons.edit_note_rounded,
                title: 'Ghi tiến độ vào Notion',
                subtitle:
                    'Bắt đầu > In progress · xong block > tick to-do · xong '
                    'hết > Done',
                trailing: Switch(
                  value: link.writeBack,
                  onChanged: notion.setWriteBack,
                ),
                onTap: () => notion.setWriteBack(!link.writeBack),
              ),
            ),
          ],
        ),
        const GroupTitle('Nhiều máy'),
        GroupCard(
          children: [
            MergeSemantics(
              child: GroupRow(
                icon: Icons.devices_rounded,
                title: 'Đồng bộ phiên giữa các máy',
                subtitle: _logStatus(),
                trailing: Switch(
                  value: link.logSync,
                  onChanged: notion.setLogSync,
                ),
                onTap: () => notion.setLogSync(!link.logSync),
              ),
            ),
            if (link.logSync && notion.logProblem != null)
              _Message(ok: false, text: notion.logProblem!, inCard: true),
          ],
        ),
        const GroupTitle('Nhật ký sync'),
        GroupCard(
          children: [
            if (notion.log.isEmpty)
              const GroupRow(icon: Icons.history_rounded, title: 'Chưa có gì'),
            for (final line in notion.log.take(20))
              GroupRow(
                leading: Icon(
                  line.ok ? Icons.check_rounded : Icons.error_outline_rounded,
                  size: 20,
                  color: line.ok ? c.textSecondary : PomoTokens.today,
                ),
                title: line.text,
                subtitle:
                    '${dayMonth(line.at.toLocal())} ${hourMinute(line.at.toLocal())}',
              ),
          ],
        ),
        const GroupTitle('Máy này'),
        GroupCard(
          children: [
            const GroupRow(
              icon: Icons.key_rounded,
              title: 'Token trong kho bảo mật của máy',
              subtitle:
                  'Mất máy: xoá connection của máy đó trong Developer '
                  'portal, các máy khác vẫn chạy',
            ),
            GroupRow(
              icon: Icons.link_off_rounded,
              title: 'Ngắt kết nối',
              subtitle: 'Xoá token và bản sao Schedule trên máy này',
              onTap: () => _disconnect(context),
            ),
          ],
        ),
      ],
    );
  }
}
