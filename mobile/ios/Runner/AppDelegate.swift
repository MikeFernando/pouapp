import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    clearStaleLaunchSnapshot()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// iOS keeps showing the previous launch image until this snapshot is removed.
  private func clearStaleLaunchSnapshot() {
    let revisionKey = "pouLaunchScreenRevision"
    let revision = "basket-v2"
    let defaults = UserDefaults.standard
    guard defaults.string(forKey: revisionKey) != revision else { return }
    let splashBoard = (NSHomeDirectory() as NSString).appendingPathComponent("Library/SplashBoard")
    try? FileManager.default.removeItem(atPath: splashBoard)
    defaults.set(revision, forKey: revisionKey)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
