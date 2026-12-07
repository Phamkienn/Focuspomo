import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// Windows only: the display stays on (no sleep, no screen saver) while
/// [on]; off hands it back to the user's power settings.
void windowsKeepDisplayOn(bool on) {
  SetThreadExecutionState(
    on ? ES_CONTINUOUS | ES_DISPLAY_REQUIRED : ES_CONTINUOUS,
  );
}

final _paths = <String, Pointer<Utf16>>{};

/// Windows only: plays the WAV file at [path] without waiting for it, and
/// stops whatever Pomo sound was still playing.
void windowsPlayWav(String path) {
  // Kept for the life of the app: a handful of short strings.
  final name = _paths.putIfAbsent(path, path.toNativeUtf16);
  PlaySound(PCWSTR(name), null, SND_FILENAME | SND_ASYNC | SND_NODEFAULT);
}
