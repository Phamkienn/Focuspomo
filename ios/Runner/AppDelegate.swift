import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Lets PomoNotifyPlugin show the "time's up" alert while the app is open.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PomoNotifyPlugin") {
      PomoNotifyPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PomoScreenPlugin") {
      PomoScreenPlugin.register(with: registrar)
    }
  }
}

/// How the screen is turned, for the tomato pile's gravity ("pomo/screen").
///
/// Answers in Android's terms: quarter turns of the picture against the
/// device held upright, 1 when the device is turned a quarter to the left.
final class PomoScreenPlugin: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "pomo/screen", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(PomoScreenPlugin(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "rotation" else {
      result(FlutterMethodNotImplemented)
      return
    }
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    switch scene?.interfaceOrientation {
    case .portrait?: result(0)
    // Home button (or bottom edge) on the right: turned a quarter to the left.
    case .landscapeRight?: result(1)
    case .portraitUpsideDown?: result(2)
    case .landscapeLeft?: result(3)
    default: result(nil)
    }
  }
}

/// Timer alerts for the "pomo/notify" channel (see lib/services/timer_alerts.dart).
///
/// Schedules the "time's up" alert and, while a focus is paused, the "pause
/// is over" alert. The countdown on the lock screen is a Live Activity
/// (LockScreenCountdown.swift). Everything stays on the device.
final class PomoNotifyPlugin: NSObject, FlutterPlugin {
  private static let endId = "pomo.timer.end"
  private static let pauseId = "pomo.timer.pause"
  private static let ids = [endId, pauseId]

  private static func alert(
    _ id: String, title: String, body: String, atMs: Double
  ) -> UNNotificationRequest {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    content.sound = .default
    let seconds = max(1, atMs / 1000 - Date().timeIntervalSince1970)
    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
    return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "pomo/notify", binaryMessenger: registrar.messenger())
    let instance = PomoNotifyPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.addApplicationDelegate(instance)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let center = UNUserNotificationCenter.current()
    switch call.method {
    case "requestPermission":
      center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
        DispatchQueue.main.async { result(granted) }
      }
    case "schedule":
      guard let args = call.arguments as? [String: Any],
            let endMs = (args["endMs"] as? NSNumber)?.doubleValue
      else {
        result(FlutterError(code: "bad_args", message: "endMs is missing", details: nil))
        return
      }
      center.removePendingNotificationRequests(withIdentifiers: Self.ids)
      center.removeDeliveredNotifications(withIdentifiers: Self.ids)
      center.add(Self.alert(
        Self.endId,
        title: args["doneTitle"] as? String ?? "Pomo",
        body: args["doneBody"] as? String ?? "",
        atMs: endMs))
      if let pauseMs = (args["pauseUntilMs"] as? NSNumber)?.doubleValue {
        center.add(Self.alert(
          Self.pauseId,
          title: args["pauseTitle"] as? String ?? "Pomo",
          body: args["pauseBody"] as? String ?? "",
          atMs: pauseMs))
      }
      if #available(iOS 16.2, *) {
        LockScreenCountdown.show(LockScreenCountdown.state(from: args, endMs: endMs))
      }
      result(nil)
    case "cancel":
      center.removePendingNotificationRequests(withIdentifiers: Self.ids)
      center.removeDeliveredNotifications(withIdentifiers: Self.ids)
      if #available(iOS 16.2, *) {
        LockScreenCountdown.end()
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Show the alert as a banner with sound even when the app is open.
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    guard Self.ids.contains(notification.request.identifier) else {
      completionHandler([])
      return
    }
    completionHandler([.banner, .list, .sound])
  }
}
