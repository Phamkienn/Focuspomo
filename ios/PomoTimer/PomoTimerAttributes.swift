import ActivityKit
import Foundation

/// The countdown on the lock screen (a Live Activity). The app starts and
/// updates it (LockScreenCountdown.swift); the PomoTimer extension draws it.
/// This file is built into both, so both agree on what it holds.
///
/// No task names: anyone near the iPad can read the lock screen.
@available(iOS 16.1, *)
struct PomoTimerAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    /// When the focus or break ends. While paused: when it ends if it runs
    /// on by itself once the pause is over.
    var end: Date
    var title: String
    var text: String
    /// Shown once [end] has passed and the app has not been opened yet.
    var doneTitle: String
    var doneBody: String
    /// Paused: when the pause runs out by itself, and the words then.
    var pauseUntil: Date?
    var resumedTitle: String?
    var resumedText: String?
  }
}
