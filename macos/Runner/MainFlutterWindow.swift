import Cocoa
import FlutterMacOS

struct OverlayWindowConfig {
  let width: CGFloat
  let height: CGFloat
  let corner: OverlayCorner
  let margin: CGFloat

  enum OverlayCorner: String {
    case topLeft
    case topRight
  }

  init(dictionary: [String: Any]) {
    let widthValue = OverlayWindowConfig.cgFloat(from: dictionary["width"]) ?? 320
    let heightValue = OverlayWindowConfig.cgFloat(from: dictionary["height"]) ?? 420
    width = widthValue > 0 ? widthValue : 320
    height = heightValue > 0 ? heightValue : 420

    if let cornerString = dictionary["corner"] as? String,
       let parsed = OverlayCorner(rawValue: cornerString) {
      corner = parsed
    } else {
      corner = .topRight
    }

    let marginValue = OverlayWindowConfig.cgFloat(from: dictionary["margin"]) ?? 24
    margin = max(0, marginValue)
  }

  private static func cgFloat(from value: Any?) -> CGFloat? {
    if let number = value as? NSNumber {
      return CGFloat(truncating: number)
    }
    if let doubleValue = value as? Double {
      return CGFloat(doubleValue)
    }
    if let intValue = value as? Int {
      return CGFloat(intValue)
    }
    if let stringValue = value as? String, let doubleValue = Double(stringValue) {
      return CGFloat(doubleValue)
    }
    return nil
  }
}

final class OverlayPanel: NSPanel {
  override var canBecomeKey: Bool {
    return true
  }

  override var canBecomeMain: Bool {
    return false
  }
}

final class OverlayWindowController {
  static let shared = OverlayWindowController()

  private var panel: NSPanel?
  private var flutterEngine: FlutterEngine?
  private var flutterViewController: FlutterViewController?
  private var overlayChannel: FlutterMethodChannel?
  private var pendingHostActive: Bool = false

  private init() {}

  func show(config: OverlayWindowConfig) {
    let window = providePanel()
    updateFrame(window: window, config: config)
    window.orderFrontRegardless()
  }

  func hide() {
    panel?.orderOut(nil)
  }

  func update(config: OverlayWindowConfig) {
    guard let window = panel else { return }
    updateFrame(window: window, config: config)
  }

  private func providePanel() -> NSPanel {
    if let existing = panel {
      return existing
    }

    let frame = NSRect(x: 0, y: 0, width: 320, height: 420)
    let window = OverlayPanel(
      contentRect: frame,
      styleMask: [.borderless],
      backing: .buffered,
      defer: false
    )

    window.isFloatingPanel = true
    window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
    window.isReleasedWhenClosed = false
    window.level = .statusBar
    window.backgroundColor = .clear
    window.isOpaque = false
    window.hasShadow = true
    window.hidesOnDeactivate = false
    window.acceptsMouseMovedEvents = true
    window.becomesKeyOnlyIfNeeded = false
    window.ignoresMouseEvents = false

    if let overlayController = ensureFlutterController() {
      window.contentViewController = overlayController
      OverlayChannelRegistrar.shared.configure(for: overlayController)
      configureOverlayChannel(for: overlayController)
      overlayController.view.wantsLayer = true
      overlayController.view.layer?.cornerRadius = 12
      overlayController.view.layer?.masksToBounds = false
      overlayController.view.layer?.backgroundColor = NSColor.clear.cgColor
      overlayController.backgroundColor = NSColor.clear
      overlayController.view.window?.isOpaque = false
    }

    panel = window
    return window
  }

  func activate() {
    let window = providePanel()
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }

  private func updateFrame(window: NSPanel, config: OverlayWindowConfig) {
    guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
    let visible = screen.visibleFrame
    let originY = visible.maxY - config.height - config.margin
    let originX: CGFloat

    switch config.corner {
    case .topLeft:
      originX = visible.minX + config.margin
    case .topRight:
      originX = visible.maxX - config.width - config.margin
    }

    let frame = NSRect(x: originX, y: originY, width: config.width, height: config.height)
    window.setFrame(frame, display: true, animate: false)
  }

  private func ensureFlutterController() -> FlutterViewController? {
    if flutterEngine == nil {
      let engine = FlutterEngine(name: "lifehud-overlay-engine", project: nil)
      engine.run(withEntrypoint: "overlayMain")
      RegisterGeneratedPlugins(registry: engine)
      flutterEngine = engine
    }

    if flutterViewController == nil, let engine = flutterEngine {
      flutterViewController = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
      if let controller = flutterViewController {
        configureOverlayChannel(for: controller)
      }
    }

    return flutterViewController
  }

  private func configureOverlayChannel(for controller: FlutterViewController) {
    if overlayChannel != nil { return }
    overlayChannel = FlutterMethodChannel(
      name: "lifehud/overlay_control",
      binaryMessenger: controller.engine.binaryMessenger
    )
    overlayChannel?.invokeMethod("setHostActive", arguments: pendingHostActive)
  }

  func setHostActive(_ active: Bool) {
    pendingHostActive = active
    guard let controller = ensureFlutterController() else { return }
    configureOverlayChannel(for: controller)
    overlayChannel?.invokeMethod("setHostActive", arguments: active)
  }
}

final class OverlayChannelRegistrar {
  static let shared = OverlayChannelRegistrar()

  private var channel: FlutterMethodChannel?

  private init() {}

  func configure(for controller: FlutterViewController) {
    guard channel == nil else { return }

    let methodChannel = FlutterMethodChannel(
      name: "lifehud/desktop_overlay",
      binaryMessenger: controller.engine.binaryMessenger
    )

    methodChannel.setMethodCallHandler { call, result in
      switch call.method {
      case "createOrShow":
        let arguments = call.arguments as? [String: Any] ?? [:]
        let config = OverlayWindowConfig(dictionary: arguments)
        OverlayWindowController.shared.show(config: config)
        result(nil)
      case "update":
        let arguments = call.arguments as? [String: Any] ?? [:]
        let config = OverlayWindowConfig(dictionary: arguments)
        OverlayWindowController.shared.update(config: config)
        result(nil)
      case "hide":
        OverlayWindowController.shared.hide()
        result(nil)
      case "setHostActive":
        let active = call.arguments as? Bool ?? false
        OverlayWindowController.shared.setHostActive(active)
        result(nil)
      case "activate":
        OverlayWindowController.shared.activate()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    channel = methodChannel
  }
}

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    OverlayChannelRegistrar.shared.configure(for: flutterViewController)

    super.awakeFromNib()
  }
}
