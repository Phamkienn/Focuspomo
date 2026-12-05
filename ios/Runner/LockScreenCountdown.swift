import ActivityKit
import Foundation

/// Starts, updates and ends Pomo's countdown on the lock screen (a Live
/// Activity, drawn by the PomoTimer extension). iPad shows it from
/// iPadOS 17; the user can switch it off in Settings > Pomo.
///
/// Nothing leaves the device: no push token is requested, so only the app
/// itself can change what the lock screen shows.
@available(iOS 16.2, *)
enum LockScreenCountdown {
  /// The last change, so that changes apply one after another, in order.
  private static var last: Task<Void, Never>?

  /// Shows [state] (replacing what was there) until [state.end], or until
  /// the pause runs out when paused.
  static func show(_ state: PomoTimerAttributes.ContentState) {
    let content = ActivityContent(state: state, staleDate: state.pauseUntil ?? state.end)
    after {
      let all = Activity<PomoTimerAttributes>.activities
      // One swiped away from the lock screen is not brought back by an
      // update; a new one is started instead.
      let shown = all.first { $0.activityState == .active || $0.activityState == .stale }
      for other in all where other.id != shown?.id {
        await other.end(nil, dismissalPolicy: .immediate)
      }
      guard ActivityAuthorizationInfo().areActivitiesEnabled else {
        await shown?.end(nil, dismissalPolicy: .immediate)
        return
      }
      if let shown {
        await shown.update(content)
      } else {
        // Fails when the app is not in front; the next change tries again.
        _ = try? Activity.request(
          attributes: PomoTimerAttributes(), content: content, pushType: nil)
      }
    }
  }

  /// Nothing is running: the countdown goes away at once.
  static func end() {
    after {
      for activity in Activity<PomoTimerAttributes>.activities {
        await activity.end(nil, dismissalPolicy: .immediate)
      }
    }
  }

  private static func after(_ change: @escaping () async -> Void) {
    let previous = last
    last = Task {
      await previous?.value
      await change()
    }
  }

  /// The countdown described by the "schedule" call of "pomo/notify".
  static func state(from args: [String: Any], endMs: Double) -> PomoTimerAttributes.ContentState {
    func date(_ ms: Double) -> Date { Date(timeIntervalSince1970: ms / 1000) }
    return PomoTimerAttributes.ContentState(
      end: date(endMs),
      title: args["runningTitle"] as? String ?? "Pomo",
      text: args["runningText"] as? String ?? "",
      doneTitle: args["doneTitle"] as? String ?? "Pomo",
      doneBody: args["doneBody"] as? String ?? "",
      pauseUntil: (args["pauseUntilMs"] as? NSNumber).map { date($0.doubleValue) },
      resumedTitle: args["resumedTitle"] as? String,
      resumedText: args["resumedText"] as? String)
  }
}
