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
  }
}

/// Timer alerts for the "pomo/notify" channel (see lib/services/timer_alerts.dart).
///
/// iOS has no ongoing countdown notification, so only the "time's up" alert
/// is scheduled. Everything stays on the device.
final class PomoNotifyPlugin: NSObject, FlutterPlugin {
  private static let endId = "pomo.timer.end"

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
      let content = UNMutableNotificationContent()
      content.title = args["doneTitle"] as? String ?? "Pomo"
      content.body = args["doneBody"] as? String ?? ""
      content.sound = .default
      let seconds = max(1, endMs / 1000 - Date().timeIntervalSince1970)
      let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
      center.removePendingNotificationRequests(withIdentifiers: [Self.endId])
      center.removeDeliveredNotifications(withIdentifiers: [Self.endId])
      center.add(UNNotificationRequest(identifier: Self.endId, content: content, trigger: trigger))
      result(nil)
    case "cancel":
      center.removePendingNotificationRequests(withIdentifiers: [Self.endId])
      center.removeDeliveredNotifications(withIdentifiers: [Self.endId])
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
    guard notification.request.identifier == Self.endId else { return }
    completionHandler([.banner, .list, .sound])
  }
}
