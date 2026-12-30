import AppKit
import Carbon.HIToolbox

@main
@MainActor
final class Application: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private let overlay = Overlay()
  private let menu = NSMenu()
  private let preview = PreviewView()
  private var status: NSStatusItem!
  private var options = Settings()
  private var hotkey: EventHotKeyRef?
  private var eventHandler: EventHandlerRef?
  private var trackingMenu = false
  private var pauseItem: NSMenuItem!
  private var skyItem: NSMenuItem!
  private var clickItem: NSMenuItem!
  private var colorItems = [NSMenuItem]()
  private var colorItem: NSMenuItem!

  static func main() {
    let app = NSApplication.shared
    let delegate = Application()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    let prefs = UserDefaults.standard
    options.tint = Tint(rawValue: prefs.integer(forKey: "tint")) ?? .aurora
    options.skydiveOnly = prefs.bool(forKey: "onlySkydiveV2")
    options.clicksOnly = prefs.bool(forKey: "clicksOnly")
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    registerShortcut()
    buildMenu()
    status.menu = menu
    NotificationCenter.default.addObserver(
      self, selector: #selector(rebuild),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(rebuild),
      name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(rebuild),
      name: NSWorkspace.didWakeNotification, object: nil)
    rebuild()
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    status.button?.performClick(nil)
    return false
  }

  func applicationWillTerminate(_ notification: Notification) {
    overlay.stop()
    preview.pause()
    if let hotkey { UnregisterEventHotKey(hotkey) }
    if let eventHandler { RemoveEventHandler(eventHandler) }
    NSWorkspace.shared.notificationCenter.removeObserver(self)
    NotificationCenter.default.removeObserver(self)
  }

  private func registerShortcut() {
    // Register just this combination. No keyboard event monitor or accessibility access.
    var type = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let install = InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, _ in
        var key = EventHotKeyID()
        guard let event,
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            == noErr,
          key.signature == 0x474c_4f57 && key.id == 1
        else { return OSStatus(eventNotHandledErr) }
        MainActor.assumeIsolated { (NSApp.delegate as? Application)?.togglePause() }
        return noErr
      }, 1, &type, nil, &eventHandler)
    guard install == noErr else { return }
    let key = EventHotKeyID(signature: 0x474c_4f57, id: 1)
    RegisterEventHotKey(
      UInt32(kVK_ANSI_G), UInt32(controlKey | optionKey | cmdKey),
      key, GetApplicationEventTarget(), 0, &hotkey)
  }

  @discardableResult
  private func add(_ label: String, action: Selector?, to parent: NSMenu, icon: String? = nil)
    -> NSMenuItem
  {
    let item = NSMenuItem(title: label, action: action, keyEquivalent: "")
    item.target = self
    if let icon { item.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil) }
    parent.addItem(item)
    return item
  }

  private func buildMenu() {
    menu.delegate = self
    menu.autoenablesItems = false
    let sample = NSMenuItem()
    sample.view = preview
    menu.addItem(sample)
    pauseItem = add("暂停光迹", action: #selector(togglePause), to: menu)
    if hotkey != nil {
      pauseItem.keyEquivalent = "g"
      pauseItem.keyEquivalentModifierMask = [.control, .option, .command]
    }
    menu.addItem(.separator())
    skyItem = add("仅跟随 Skydive", action: #selector(toggleSky), to: menu)
    skyItem.toolTip = "只响应 Skydive 和它的助手。你接手鼠标时，光效立即消失。"
    clickItem = add("仅显示点击", action: #selector(toggleClick), to: menu)
    colorItem = add("光色", action: nil, to: menu)
    let colors = NSMenu()
    for tint in Tint.allCases {
      let item = add(tint.name, action: #selector(chooseTint(_:)), to: colors)
      item.tag = tint.rawValue
      item.image = swatch(tint)
      colorItems.append(item)
    }
    colorItem.submenu = colors
    menu.addItem(.separator())
    add("退出光迹", action: #selector(quit), to: menu, icon: "power").keyEquivalent = "q"
  }

  private func swatch(_ tint: Tint) -> NSImage {
    NSImage(size: NSSize(width: 17, height: 17), flipped: false) { bounds in
      guard let c = NSGraphicsContext.current?.cgContext else { return false }
      c.addEllipse(in: bounds.insetBy(dx: 1.5, dy: 1.5))
      c.clip()
      c.drawLinearGradient(
        tint.gradient, start: CGPoint(x: 2, y: 13), end: CGPoint(x: 15, y: 4),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
      return true
    }
  }

  @objc private func rebuild() {
    overlay.configure(options)
    let isActive = overlay.isMonitoring
    let name = isActive ? "cursorarrow.rays" : "pause.circle"
    let label = isActive ? (options.skydiveOnly ? "光迹 · 仅跟随 Skydive" : "光迹 · 已开启") : "光迹 · 已暂停"
    status.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: label)
    status.button?.toolTip = label
    pauseItem.title = isActive ? "暂停光迹" : (options.active ? "重试鼠标监听" : "继续光迹")
    pauseItem.image = NSImage(
      systemSymbolName: isActive ? "pause.fill" : "play.fill", accessibilityDescription: nil)
    skyItem.state = options.skydiveOnly ? .on : .off
    let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    clickItem.state = options.clicksOnly || reduced ? .on : .off
    clickItem.isEnabled = !reduced
    clickItem.title = reduced ? "仅显示点击（系统已减弱动态效果）" : "仅显示点击"
    colorItem.title = "光色 · " + options.tint.name
    colorItem.image = swatch(options.tint)
    for item in colorItems { item.state = item.tag == options.tint.rawValue ? .on : .off }
    if trackingMenu { preview.play(options) }
  }

  func menuWillOpen(_ menu: NSMenu) {
    trackingMenu = true
    preview.play(options)
  }
  func menuDidClose(_ menu: NSMenu) {
    trackingMenu = false
    preview.pause()
  }

  @objc private func togglePause() {
    options.active = !overlay.isMonitoring
    rebuild()
  }
  @objc private func toggleSky() {
    options.skydiveOnly.toggle()
    UserDefaults.standard.set(options.skydiveOnly, forKey: "onlySkydiveV2")
    rebuild()
  }
  @objc private func toggleClick() {
    options.clicksOnly.toggle()
    UserDefaults.standard.set(options.clicksOnly, forKey: "clicksOnly")
    rebuild()
  }
  @objc private func chooseTint(_ sender: NSMenuItem) {
    guard let tint = Tint(rawValue: sender.tag) else { return }
    options.tint = tint
    UserDefaults.standard.set(tint.rawValue, forKey: "tint")
    rebuild()
  }
  @objc private func quit() { NSApp.terminate(nil) }
}
