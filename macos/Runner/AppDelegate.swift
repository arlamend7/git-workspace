import Cocoa
import FlutterMacOS
import ServiceManagement
import UserNotifications

@main
class AppDelegate: FlutterAppDelegate, UNUserNotificationCenterDelegate {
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
                          keyEquivalent: "o")
    open.target = self
    menu.addItem(open)
    let refresh = NSMenuItem(title: "Refresh repositories",
                             action: #selector(refreshRepositories),
                             keyEquivalent: "r")
    refresh.target = self
    menu.addItem(refresh)
    let settings = NSMenuItem(title: "Settings…",
                              action: #selector(openSettings),
                              keyEquivalent: ",")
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

  override func applicationDidFinishLaunching(_ notification: Notification) {
    super.applicationDidFinishLaunching(notification)

    // The app menu's "Preferences…" (⌘,) has no action in the storyboard.
    // Route it to the same Settings page as the status menu.
    if let appMenu = NSApp.mainMenu?.items.first?.submenu,
      let preferences = appMenu.items.first(where: { $0.keyEquivalent == "," })
    {
      preferences.target = self
      preferences.action = #selector(openSettings)
      let advanced = NSMenuItem(title: "Advanced Settings…",
                                action: #selector(openAdvancedSettings),
                                keyEquivalent: "")
      advanced.target = self
      appMenu.insertItem(advanced, at: appMenu.index(of: preferences) + 1)
    }
    guard let controller = mainFlutterWindow?.contentViewController as? FlutterViewController else {
      return
    }
    UNUserNotificationCenter.current().delegate = self
    let notifications = FlutterMethodChannel(
      name: "net.devcom.gitWorkspace/notifications",
      binaryMessenger: controller.engine.binaryMessenger
    )
    notifications.setMethodCallHandler { call, result in
      let center = UNUserNotificationCenter.current()
      switch call.method {
      case "requestPermission":
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
          DispatchQueue.main.async {
            if error != nil {
              result(FlutterError(code: "notifications_unavailable", message: nil, details: nil))
            } else {
              result(granted)
            }
          }
        }
      case "fetchFailed":
        let content = UNMutableNotificationContent()
        content.title = "Git Workspace"
        content.body = "Background Git fetch could not complete. Check your repositories."
        let request = UNNotificationRequest(identifier: "background-fetch-failed",
                                             content: content, trigger: nil)
        center.add(request) { error in
          DispatchQueue.main.async {
            if error != nil {
              result(FlutterError(code: "notification_failed", message: nil, details: nil))
            } else {
              result(nil)
            }
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    let channel = FlutterMethodChannel(
      name: "net.devcom.gitWorkspace/loginStartup",
      binaryMessenger: controller.engine.binaryMessenger
    )
    channel.setMethodCallHandler { call, result in
      guard #available(macOS 13.0, *) else {
        result("unsupported")
        return
      }
      let service = SMAppService.mainApp
      switch call.method {
      case "status":
        result(Self.loginStartupStatus(service.status))
      case "change":
        guard let enabled = call.arguments as? Bool else {
          result(FlutterError(code: "invalid_preference", message: nil, details: nil))
          return
        }
        if service.status == .notFound {
          result("unsupported")
          return
        }
        do {
          if enabled && service.status == .notRegistered {
            try service.register()
          } else if !enabled && (service.status == .enabled || service.status == .requiresApproval) {
            try service.unregister()
          }
          result(Self.loginStartupStatus(service.status))
        } catch {
          if service.status == .requiresApproval {
            result("approvalRequired")
          } else {
            result(FlutterError(code: "login_startup_failed", message: nil, details: nil))
          }
        }
      case "approvalSettings":
        SMAppService.openSystemSettingsLoginItems()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter,
                              willPresent notification: UNNotification,
                              withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    completionHandler([.banner, .list])
  }

  @available(macOS 13.0, *)
  private static func loginStartupStatus(_ status: SMAppService.Status) -> String {
    switch status {
    case .notRegistered: return "disabled"
    case .enabled: return "enabled"
    case .requiresApproval: return "approvalRequired"
    case .notFound: return "unsupported"
    @unknown default: return "unavailable"
    }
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

  @objc private func openAdvancedSettings() {
    openWorkspace()
    sendCommand("advancedSettings")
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
