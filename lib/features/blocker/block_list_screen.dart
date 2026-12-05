import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../domain/block_list.dart';
import '../../services/app_blocker.dart';
import '../../theme/pomo_theme.dart';
import '../../widgets/grouped.dart';
import 'blocker_controller.dart';

/// Opens this device's block list.
Future<void> openBlockList(BuildContext context) {
  return Navigator.of(context)
      .push<void>(MaterialPageRoute(builder: (_) => const BlockListScreen()));
}

/// Choose the apps (Samsung) or programs and title words (Windows) kept
/// away during a focus. Every change is saved at once.
class BlockListScreen extends StatefulWidget {
  const BlockListScreen({super.key});

  @override
  State<BlockListScreen> createState() => _BlockListScreenState();
}

class _BlockListScreenState extends State<BlockListScreen> {
  late BlockerController _blocker;
  Future<List<PickableApp>>? _apps;
  final _search = TextEditingController();
  final _exe = TextEditingController();
  final _word = TextEditingController();
  String _query = '';
  String? _exeError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _blocker = AppScope.of(context).blocker;
    _apps ??= _blocker.apps();
  }

  @override
  void dispose() {
    _search.dispose();
    _exe.dispose();
    _word.dispose();
    super.dispose();
  }

  void _reload() => setState(() => _apps = _blocker.apps());

  void _change(BlockList next) {
    if (_blocker.setList(next)) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Đang chặn nghiêm ngặt: đổi sau khi hết phiên'),
        ),
      );
  }

  void _toggle(String id, String label, {required bool on}) {
    final list = _blocker.list;
    _change(
      on ? list.withApp(BlockedApp(id: id, label: label)) : list.withoutApp(id),
    );
  }

  void _addExe() {
    final exe = BlockList.exeName(_exe.text);
    final String? error;
    if (exe == null) {
      error = 'Nhập tên chương trình, VD: discord.exe';
    } else if (BlockList.windowsAlwaysAllowed.contains(exe)) {
      error = 'Chương trình của hệ thống, không chặn được';
    } else {
      error = null;
      _toggle(exe, BlockList.exeLabel(exe), on: true);
      _exe.clear();
    }
    setState(() => _exeError = error);
  }

  void _addWord([String? word]) {
    final text = word ?? _word.text;
    if (text.trim().isEmpty) return;
    _change(_blocker.list.withKeyword(text));
    if (word == null) _word.clear();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final windows = _blocker.platform == BlockerPlatform.windows;
    return Scaffold(
      backgroundColor: c.grouped,
      appBar: AppBar(
        backgroundColor: c.grouped,
        foregroundColor: c.textPrimary,
        title: const Text(
          'Danh sách chặn',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        actions: [
          if (windows)
            IconButton(
              tooltip: 'Tải lại chương trình đang mở',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _reload,
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _blocker,
        builder: (context, _) => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: FutureBuilder<List<PickableApp>>(
              future: _apps,
              builder: (context, snapshot) {
                final apps = snapshot.data;
                final locked = _blocker.strictNow;
                return ListView(
                  padding: const EdgeInsets.only(bottom: 40),
                  children: [
                    if (locked)
                      const _Note(
                        icon: Icons.lock_clock_rounded,
                        text:
                            'Đang chặn ở chế độ nghiêm ngặt: đổi danh sách '
                            'sau khi hết phiên.',
                      ),
                    if (windows)
                      ..._windows(apps ?? const [], locked: locked)
                    else
                      ..._android(apps, locked: locked),
                    const SizedBox(height: 16),
                    const _Note(
                      icon: Icons.checklist_rounded,
                      text:
                          'Danh sách dùng chung cho mọi task. Task nào không '
                          'cần chặn (VD: Thư giãn) thì tắt “Chặn app khi tập '
                          'trung” khi sửa task.',
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  // Samsung ------------------------------------------------------------------

  List<Widget> _android(List<PickableApp>? apps, {required bool locked}) {
    final list = _blocker.list;
    final q = _query.trim().toLowerCase();
    bool shown(String label) => q.isEmpty || label.toLowerCase().contains(q);
    final byId = {for (final a in apps ?? const <PickableApp>[]) a.id: a};
    final picked = [
      for (final a in list.apps)
        if (shown(a.label)) a,
    ];
    final free = [
      for (final a in apps ?? const <PickableApp>[])
        if (!a.alwaysAllowed && !list.has(a.id) && shown(a.label)) a,
    ];
    final suggested = [
      for (final a in free)
        if (BlockList.androidSuggestions.contains(a.id)) a,
    ];
    final rest = [
      for (final a in free)
        if (!BlockList.androidSuggestions.contains(a.id)) a,
    ];
    final allowed = [
      for (final a in apps ?? const <PickableApp>[])
        if (a.alwaysAllowed && shown(a.label)) a,
    ];

    Widget row(String id, String label, {required bool on}) => _AppRow(
      label: label,
      icon: byId[id]?.icon,
      selected: on,
      onChanged: locked ? null : (v) => _toggle(id, label, on: v),
    );

    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: TextField(
          controller: _search,
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: 'Tìm app',
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: context.pomo.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ),
      if (picked.isNotEmpty) ...[
        GroupTitle('Đang chọn (${list.apps.length})'),
        GroupCard(
          children: [for (final a in picked) row(a.id, a.label, on: true)],
        ),
      ],
      if (apps == null)
        const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        )
      else ...[
        if (suggested.isNotEmpty) ...[
          const GroupTitle('Gợi ý'),
          GroupCard(
            children: [
              for (final a in suggested) row(a.id, a.label, on: false),
            ],
          ),
        ],
        if (rest.isNotEmpty) ...[
          const GroupTitle('Tất cả app'),
          GroupCard(
            children: [for (final a in rest) row(a.id, a.label, on: false)],
          ),
        ],
        if (allowed.isNotEmpty) ...[
          const GroupTitle('Luôn cho phép'),
          GroupCard(
            children: [
              for (final a in allowed)
                _AppRow(
                  label: a.label,
                  icon: a.icon,
                  selected: false,
                  note: 'Không chặn: gọi điện, tin nhắn, bản đồ, xác thực…',
                  onChanged: null,
                ),
            ],
          ),
        ],
        if (picked.isEmpty && free.isEmpty && allowed.isEmpty)
          const _Note(icon: Icons.search_off_rounded, text: 'Không thấy app'),
      ],
    ];
  }

  // Windows ------------------------------------------------------------------

  List<Widget> _windows(List<PickableApp> running, {required bool locked}) {
    final list = _blocker.list;
    final runningIds = {for (final a in running) a.id};
    final open = [
      for (final a in running)
        if (!a.alwaysAllowed && !list.has(a.id)) a,
    ];
    final suggested = [
      for (final MapEntry(key: exe, value: label)
          in BlockList.windowsSuggestions.entries)
        if (!list.has(exe) && !runningIds.contains(exe)) (exe, label),
    ];

    Widget row(String id, String label, {required bool on}) => _AppRow(
      label: label,
      note: id,
      selected: on,
      onChanged: locked ? null : (v) => _toggle(id, label, on: v),
    );

    return [
      const _Note(
        icon: Icons.lock_rounded,
        text:
            'Pomo chỉ xem tên chương trình (.exe) và tiêu đề cửa sổ đang ở '
            'trên cùng. Không đọc nội dung, không dùng Internet.',
      ),
      if (list.apps.isNotEmpty) ...[
        GroupTitle('Đang chọn (${list.apps.length})'),
        GroupCard(
          children: [for (final a in list.apps) row(a.id, a.label, on: true)],
        ),
      ],
      if (open.isNotEmpty) ...[
        const GroupTitle('Đang mở'),
        GroupCard(
          children: [for (final a in open) row(a.id, a.label, on: false)],
        ),
      ],
      if (suggested.isNotEmpty) ...[
        const GroupTitle('Gợi ý'),
        GroupCard(
          children: [
            for (final (id, label) in suggested) row(id, label, on: false),
          ],
        ),
      ],
      const GroupTitle('Thêm chương trình khác'),
      _AddField(
        controller: _exe,
        hint: 'VD: discord.exe',
        label: 'Tên chương trình',
        error: _exeError,
        enabled: !locked,
        onAdd: _addExe,
      ),
      const GroupTitle('Từ khoá trong tiêu đề cửa sổ'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Text(
          'Chặn cửa sổ có chữ này trong tiêu đề, kể cả một tab trình duyệt '
          '(VD: YouTube). Không phân biệt hoa thường.',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.pomo.textSecondary,
          ),
        ),
      ),
      const SizedBox(height: 8),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final w in list.keywords)
              InputChip(
                label: Text(w),
                onDeleted: locked
                    ? null
                    : () => _change(_blocker.list.withoutKeyword(w)),
                deleteButtonTooltipMessage: 'Bỏ “$w”',
              ),
            for (final w in BlockList.keywordSuggestions)
              if (!list.keywords.any((k) => k.toLowerCase() == w.toLowerCase()))
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 18),
                  label: Text(w),
                  tooltip: 'Thêm “$w”',
                  onPressed: locked ? null : () => _addWord(w),
                ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      _AddField(
        controller: _word,
        hint: 'VD: Shopee',
        label: 'Từ khoá',
        enabled: !locked,
        onAdd: _addWord,
      ),
    ];
  }
}

/// An app with its icon and a checkbox.
class _AppRow extends StatelessWidget {
  const _AppRow({
    required this.label,
    required this.selected,
    required this.onChanged,
    this.icon,
    this.note,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onChanged;
  final Uint8List? icon;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    final icon = this.icon;
    final c = context.pomo;
    return MergeSemantics(
      child: Opacity(
        opacity: onChanged == null && !selected ? 0.55 : 1,
        child: GroupRow(
          title: label,
          subtitle: note,
          leading: ExcludeSemantics(
            child: SizedBox.square(
              dimension: 36,
              child: icon != null
                  ? Image.memory(
                      icon,
                      gaplessPlayback: true,
                      filterQuality: FilterQuality.medium,
                    )
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.chip,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.apps_rounded,
                        size: 20,
                        color: c.textSecondary,
                      ),
                    ),
            ),
          ),
          trailing: Checkbox(
            value: selected,
            onChanged: onChanged == null ? null : (v) => onChanged(v ?? false),
          ),
          onTap: onChanged == null ? null : () => onChanged(!selected),
        ),
      ),
    );
  }
}

/// A text field with an "Add" button.
class _AddField extends StatelessWidget {
  const _AddField({
    required this.controller,
    required this.hint,
    required this.label,
    required this.enabled,
    required this.onAdd,
    this.error,
  });

  final TextEditingController controller;
  final String hint;
  final String label;
  final bool enabled;
  final VoidCallback onAdd;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              enabled: enabled,
              maxLength: 60,
              decoration: InputDecoration(
                labelText: label,
                hintText: hint,
                errorText: error,
                counterText: '',
              ),
              onSubmitted: (_) => onAdd(),
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FilledButton(
              onPressed: enabled ? onAdd : null,
              child: const Text('Thêm'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: c.textSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.35,
                color: c.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
