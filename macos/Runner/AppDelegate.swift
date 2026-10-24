import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var launchChannel: FlutterMethodChannel?
  private var dartReady = false
  private var pendingUrls: [String] = []

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  /// Called by MainFlutterWindow once the engine exists.
  func attachLaunchChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "zaad_console/launch", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self, call.method == "ready" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self.dartReady = true
      result(nil)
      let pending = self.pendingUrls
      self.pendingUrls.removeAll()
      pending.forEach { self.deliver($0) }
    }
    launchChannel = channel
  }

  /// `zaadconsole://open?...` links, including the one that cold-started the app.
  /// LaunchServices keeps the app single-instance and routes links here.
  override func application(_ application: NSApplication, open urls: [URL]) {
    for url in urls where url.scheme?.lowercased() == "zaadconsole" {
      deliver(url.absoluteString)
    }
    NSApp.activate(ignoringOtherApps: true)
  }

  private func deliver(_ url: String) {
    guard dartReady, let channel = launchChannel else {
      pendingUrls.append(url)
      return
    }
    channel.invokeMethod("openUrl", arguments: url)
  }
}
