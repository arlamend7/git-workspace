import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var statusItem: NSStatusItem?

  override func applicationWillFinishLaunching(_ notification: Notification) {
    super.applicationWillFinishLaunching(notification)
    mainFlutterWindow?.isReleasedWhenClosed = false

    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    if let button = item.button {
      if #available(macOS 11.0, *),
        let icon = NSImage(systemSymbolName: "arrow.triangle.branch",
                           accessibilityDescription: "Git Workspace")
      {
        icon.isTemplate = true
        button.image = icon
      } else {
        button.title = "Git"
      }
      button.toolTip = "Git Workspace"
    }

    let menu = NSMenu()
    let open = NSMenuItem(title: "Open Git Workspace",
                          action: #selector(openWorkspace),
                          keyEquivalent: "")
    open.target = self
    menu.addItem(open)
    let refresh = NSMenuItem(title: "Refresh repositories",
                             action: #selector(refreshRepositories),
                             keyEquivalent: "")
    refresh.target = self
    menu.addItem(refresh)
    let settings = NSMenuItem(title: "Settings",
                              action: #selector(openSettings),
                              keyEquivalent: "")
    settings.target = self
    menu.addItem(settings)
    menu.addItem(.separator())
    let quit = NSMenuItem(title: "Quit Git Workspace",
                          action: #selector(NSApplication.terminate(_:)),
                          keyEquivalent: "q")
    quit.target = NSApp
    menu.addItem(quit)
    item.menu = menu
    statusItem = item
  }

  private func sendCommand(_ command: String) {
    guard let controller = mainFlutterWindow?.contentViewController as? FlutterViewController else {
      return
    }
    FlutterMethodChannel(name: "net.devcom.gitWorkspace/desktop",
                         binaryMessenger: controller.engine.binaryMessenger)
      .invokeMethod(command, arguments: nil)
  }

  @objc private func refreshRepositories() {
    sendCommand("refresh")
  }

  @objc private func openSettings() {
    openWorkspace()
    sendCommand("settings")
  }

  @objc private func openWorkspace() {
    if let window = mainFlutterWindow {
      if window.isMiniaturized {
        window.deminiaturize(nil)
      }
      window.makeKeyAndOrderFront(nil)
    }
    NSApp.activate(ignoringOtherApps: true)
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication,
                                               hasVisibleWindows flag: Bool) -> Bool {
    if !flag {
      openWorkspace()
    }
    return true
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return statusItem == nil
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
