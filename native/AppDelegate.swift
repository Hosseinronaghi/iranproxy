import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var indicator: NSStatusItem?
  override func applicationDidFinishLaunching(_ notification: Notification) {
    super.applicationDidFinishLaunching(notification)
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.button?.image = NSImage(systemSymbolName: "network", accessibilityDescription: "IranProxy")
    let menu = NSMenu()
    let show = NSMenuItem(title: "IranProxy", action: #selector(restoreApp), keyEquivalent: "")
    show.target = self
    menu.addItem(show)
    menu.addItem(NSMenuItem.separator())
    menu.addItem(withTitle: "Quit IranProxy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    item.menu = menu
    indicator = item
  }
  @objc private func restoreApp() {
    NSApp.activate(ignoringOtherApps: true)
    NSApp.windows.first(where: { $0 is MainFlutterWindow })?.makeKeyAndOrderFront(nil)
  }
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
}
