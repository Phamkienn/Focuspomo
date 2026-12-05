import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import '../domain/block_list.dart';
import 'app_blocker.dart';
import 'windows_blocker.dart';

/// [WindowsApi] through user32 and kernel32. Reads only which program owns
/// a window and the window's title: no screen content, no keystrokes, no
/// hooks into other programs. Used on Windows only.
class Win32WindowsApi implements WindowsApi {
  Win32WindowsApi() : _ownPid = GetCurrentProcessId();

  final int _ownPid;

  @override
  FrontWindow? front() {
    final hwnd = GetForegroundWindow();
    if (hwnd.address == 0) return null;
    final pid = _pid(hwnd);
    final own = pid == _ownPid;
    return FrontWindow(
      handle: hwnd.address,
      exe: own ? '' : _exe(pid),
      title: own ? '' : _title(hwnd),
      own: own,
    );
  }

  @override
  List<PickableApp> openPrograms() {
    final seen = <String>{};
    final programs = <PickableApp>[];
    for (final hwnd in _visibleWindows()) {
      if (!_isAppWindow(hwnd)) continue;
      final pid = _pid(hwnd);
      if (pid == _ownPid) continue;
      final exe = _exe(pid);
      if (exe.isEmpty || !seen.add(exe)) continue;
      programs.add(
        PickableApp(
          id: exe,
          label: BlockList.exeLabel(exe),
          alwaysAllowed: BlockList.windowsAlwaysAllowed.contains(exe),
        ),
      );
    }
    return programs;
  }

  @override
  void minimize(int handle) {
    // Async: a frozen program's window must not freeze Pomo too.
    ShowWindowAsync(HWND(Pointer.fromAddress(handle)), SW_MINIMIZE);
  }

  @override
  void showPomo() {
    HWND? pomo;
    for (final hwnd in _visibleWindows()) {
      if (_pid(hwnd) == _ownPid && _isAppWindow(hwnd)) {
        pomo = hwnd;
        break;
      }
    }
    if (pomo == null) return;
    if (IsIconic(pomo)) ShowWindow(pomo, SW_RESTORE);
    // Windows refuses a plain "come to the front" from a program in the
    // background; topmost for a moment puts Pomo on top all the same.
    final keep = SET_WINDOW_POS_FLAGS(SWP_NOMOVE | SWP_NOSIZE);
    SetWindowPos(pomo, HWND_TOPMOST, 0, 0, 0, 0, keep);
    SetWindowPos(pomo, HWND_NOTOPMOST, 0, 0, 0, 0, keep);
    SetForegroundWindow(pomo);
  }

  // Helpers --------------------------------------------------------------------

  /// A window on the taskbar: titled, not owned by another, not a tool
  /// window.
  bool _isAppWindow(HWND hwnd) {
    if (_title(hwnd).isEmpty) return false;
    if (GetWindow(hwnd, GW_OWNER).value.address != 0) return false;
    final exStyle = GetWindowLongPtr(hwnd, GWL_EXSTYLE).value;
    return exStyle & WS_EX_TOOLWINDOW == 0;
  }

  static List<HWND> _visibleWindows() {
    final found = <HWND>[];
    int visit(Pointer hwnd, int _) {
      final window = HWND(hwnd);
      if (IsWindowVisible(window)) found.add(window);
      return TRUE;
    }

    final callback = NativeCallable<WNDENUMPROC>.isolateLocal(
      visit,
      exceptionalReturn: FALSE,
    );
    try {
      EnumWindows(callback.nativeFunction, LPARAM(0));
    } finally {
      callback.close();
    }
    return found;
  }

  static int _pid(HWND hwnd) => using((arena) {
    final pid = arena<Uint32>();
    GetWindowThreadProcessId(hwnd, pid);
    return pid.value;
  });

  /// `chrome.exe` for the process [pid], or empty.
  static String _exe(int pid) {
    if (pid == 0) return '';
    final process = OpenProcess(
      PROCESS_QUERY_LIMITED_INFORMATION,
      false,
      pid,
    ).value;
    if (process.address == 0) return '';
    try {
      return using((arena) {
        const capacity = 1024;
        final size = arena<Uint32>()..value = capacity;
        final path = arena<Uint16>(capacity).cast<Utf16>();
        final ok = QueryFullProcessImageName(
          process,
          PROCESS_NAME_WIN32,
          PWSTR(path),
          size,
        ).value;
        if (!ok) return '';
        final full = path.toDartString(length: size.value);
        return full.split(RegExp(r'[\\/]')).last.toLowerCase();
      });
    } finally {
      CloseHandle(process);
    }
  }

  static String _title(HWND hwnd) {
    final length = GetWindowTextLength(hwnd).value;
    if (length <= 0) return '';
    return using((arena) {
      final text = arena<Uint16>(length + 1).cast<Utf16>();
      final got = GetWindowText(hwnd, PWSTR(text), length + 1).value;
      return got <= 0 ? '' : text.toDartString(length: got);
    });
  }
}
