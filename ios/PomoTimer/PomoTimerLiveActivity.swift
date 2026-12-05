import ActivityKit
import SwiftUI
import WidgetKit

/// Pomo's countdown on the lock screen (iPad: iPadOS 17 and later) and in
/// the Dynamic Island (iPhone). Drawn from what the app last sent; the
/// clock counts down by itself, so the app does not need to run.
@main
struct PomoWidgets: WidgetBundle {
  var body: some Widget {
    PomoTimerLiveActivity()
  }
}

struct PomoTimerLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: PomoTimerAttributes.self) { context in
      LockScreenView(shown: Shown(context.state, stale: context.isStale))
        .activityBackgroundTint(Palette.background)
        .activitySystemActionForegroundColor(Palette.text)
    } dynamicIsland: { context in
      let shown = Shown(context.state, stale: context.isStale)
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Badge(symbol: shown.symbol, size: 36)
        }
        DynamicIslandExpandedRegion(.trailing) {
          ClockText(clock: shown.clock)
            .font(.system(size: 30, weight: .heavy, design: .rounded))
            .frame(maxWidth: 120, alignment: .trailing)
        }
        DynamicIslandExpandedRegion(.bottom) {
          VStack(alignment: .leading, spacing: 2) {
            Text(shown.title).font(.headline)
            Text(shown.text).font(.subheadline).foregroundStyle(.secondary)
          }
          .lineLimit(1)
          .frame(maxWidth: .infinity, alignment: .leading)
        }
      } compactLeading: {
        Image(systemName: shown.symbol).foregroundStyle(Palette.tomato)
      } compactTrailing: {
        ClockText(clock: shown.clock)
          .frame(maxWidth: 56, alignment: .trailing)
      } minimal: {
        Image(systemName: shown.symbol).foregroundStyle(Palette.tomato)
      }
    }
  }
}

/// What to show at the moment the system draws the activity: the app's
/// words while the clock runs, the pause, or "time's up" once it is over.
struct Shown {
  enum Clock {
    /// Counting down to this moment.
    case counting(Date)
    /// Stopped with this many seconds left.
    case frozen(TimeInterval)
    case over
  }

  let title: String
  let text: String
  let clock: Clock
  let symbol: String

  /// [stale]: the moment the app said to look again has come: the pause
  /// is over, or (not paused) the time is up.
  init(_ state: PomoTimerAttributes.ContentState, stale: Bool, now: Date = Date()) {
    let paused = state.pauseUntil.map { !stale && now < $0 } ?? false
    if paused, let until = state.pauseUntil {
      title = state.title
      text = state.text
      clock = .frozen(max(0, state.end.timeIntervalSince(until)))
      symbol = "pause.fill"
    } else if now >= state.end || (stale && state.pauseUntil == nil) {
      title = state.doneTitle
      text = state.doneBody
      clock = .over
      symbol = "bell.fill"
    } else if state.pauseUntil != nil {
      // The pause ran out by itself: the clock runs on.
      title = state.resumedTitle ?? state.title
      text = state.resumedText ?? state.text
      clock = .counting(state.end)
      symbol = "timer"
    } else {
      title = state.title
      text = state.text
      clock = .counting(state.end)
      symbol = "timer"
    }
  }
}

struct LockScreenView: View {
  let shown: Shown

  var body: some View {
    HStack(spacing: 14) {
      Badge(symbol: shown.symbol, size: 48)
      VStack(alignment: .leading, spacing: 3) {
        Text(shown.title)
          .font(.system(size: 19, weight: .bold, design: .rounded))
          .foregroundStyle(Palette.text)
        Text(shown.text)
          .font(.system(size: 15, weight: .semibold, design: .rounded))
          .foregroundStyle(Palette.secondary)
      }
      .lineLimit(2)
      .layoutPriority(1)
      Spacer(minLength: 8)
      ClockText(clock: shown.clock)
        .font(.system(size: 46, weight: .heavy, design: .rounded))
        .foregroundStyle(Palette.text)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: 170, alignment: .trailing)
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 16)
  }
}

/// The time left: counting by itself, stopped, or 0:00.
struct ClockText: View {
  let clock: Shown.Clock

  var body: some View {
    Group {
      switch clock {
      case .counting(let end):
        let now = Date()
        Text(timerInterval: now...max(now, end), countsDown: true)
      case .frozen(let left):
        Text(Self.format(left))
      case .over:
        Text(Self.format(0))
      }
    }
    .monospacedDigit()
    .lineLimit(1)
    .multilineTextAlignment(.trailing)
  }

  /// 24:59, or 1:02:03 from an hour on, like the running clock.
  static func format(_ seconds: TimeInterval) -> String {
    let total = Int(seconds.rounded(.up))
    let h = total / 3600
    let m = total / 60 % 60
    let s = total % 60
    return h > 0
      ? String(format: "%d:%02d:%02d", h, m, s)
      : String(format: "%d:%02d", m, s)
  }
}

/// Pomo's round tomato-orange mark with the state's symbol.
struct Badge: View {
  let symbol: String
  let size: CGFloat

  var body: some View {
    ZStack {
      Circle().fill(Palette.tomato)
      Image(systemName: symbol)
        .font(.system(size: size * 0.42, weight: .bold))
        .foregroundStyle(Palette.onTomato)
    }
    .frame(width: size, height: size)
  }
}

/// Pomo's colours (lib/theme/tokens.dart), light and dark.
enum Palette {
  static let background = dynamic(light: 0xF9E7D4, dark: 0x2E2733)
  static let text = dynamic(light: 0x5E534A, dark: 0xF3ECE6)
  static let secondary = dynamic(light: 0x6E645B, dark: 0xA9A1B0)
  static let tomato = rgb(0xFF8F3D)
  static let onTomato = rgb(0x4A3F37)

  private static func rgb(_ hex: UInt32) -> Color {
    Color(uiColor(hex))
  }

  private static func dynamic(light: UInt32, dark: UInt32) -> Color {
    Color(UIColor { $0.userInterfaceStyle == .dark ? uiColor(dark) : uiColor(light) })
  }

  private static func uiColor(_ hex: UInt32) -> UIColor {
    UIColor(
      red: CGFloat(hex >> 16 & 0xFF) / 255,
      green: CGFloat(hex >> 8 & 0xFF) / 255,
      blue: CGFloat(hex & 0xFF) / 255,
      alpha: 1)
  }
}
