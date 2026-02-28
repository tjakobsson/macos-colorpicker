import AppKit
import Carbon.HIToolbox

// MARK: - Shortcut Model

struct KeyShortcut: Codable, Equatable {
    var keyCode: UInt16
    var modifierFlags: UInt  // raw NSEvent.ModifierFlags value

    var carbonModifiers: UInt32 {
        var mods: UInt32 = 0
        let flags = NSEvent.ModifierFlags(rawValue: modifierFlags)
        if flags.contains(.command) { mods |= UInt32(cmdKey) }
        if flags.contains(.option)  { mods |= UInt32(optionKey) }
        if flags.contains(.control) { mods |= UInt32(controlKey) }
        if flags.contains(.shift)   { mods |= UInt32(shiftKey) }
        return mods
    }

    var cgEventFlags: CGEventFlags {
        var flags: CGEventFlags = []
        let ns = NSEvent.ModifierFlags(rawValue: modifierFlags)
        if ns.contains(.command) { flags.insert(.maskCommand) }
        if ns.contains(.option)  { flags.insert(.maskAlternate) }
        if ns.contains(.control) { flags.insert(.maskControl) }
        if ns.contains(.shift)   { flags.insert(.maskShift) }
        return flags
    }

    var displayString: String {
        var parts: [String] = []
        let flags = NSEvent.ModifierFlags(rawValue: modifierFlags)
        if flags.contains(.control) { parts.append("\u{2303}") }
        if flags.contains(.option)  { parts.append("\u{2325}") }
        if flags.contains(.shift)   { parts.append("\u{21E7}") }
        if flags.contains(.command) { parts.append("\u{2318}") }
        parts.append(Self.keyCodeToString(keyCode))
        return parts.joined()
    }

    static func keyCodeToString(_ keyCode: UInt16) -> String {
        let mapping: [UInt16: String] = [
            0x00: "A", 0x01: "S", 0x02: "D", 0x03: "F", 0x04: "H",
            0x05: "G", 0x06: "Z", 0x07: "X", 0x08: "C", 0x09: "V",
            0x0B: "B", 0x0C: "Q", 0x0D: "W", 0x0E: "E", 0x0F: "R",
            0x10: "Y", 0x11: "T", 0x12: "1", 0x13: "2", 0x14: "3",
            0x15: "4", 0x16: "6", 0x17: "5", 0x18: "=", 0x19: "9",
            0x1A: "7", 0x1B: "-", 0x1C: "8", 0x1D: "0", 0x1E: "]",
            0x1F: "O", 0x20: "U", 0x21: "[", 0x22: "I", 0x23: "P",
            0x25: "L", 0x26: "J", 0x27: "'", 0x28: "K", 0x29: ";",
            0x2A: "\\", 0x2B: ",", 0x2C: "/", 0x2D: "N", 0x2E: "M",
            0x2F: ".", 0x30: "Tab", 0x31: "Space", 0x32: "`",
            0x33: "Delete", 0x24: "Return", 0x35: "Escape",
            0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4",
            0x60: "F5", 0x61: "F6", 0x62: "F7", 0x64: "F8",
            0x65: "F9", 0x6D: "F10", 0x67: "F11", 0x6F: "F12",
            0x7B: "\u{2190}", 0x7C: "\u{2192}", 0x7D: "\u{2193}", 0x7E: "\u{2191}",
        ]
        return mapping[keyCode] ?? "Key\(keyCode)"
    }

    func matches(keyCode: UInt16, flags: CGEventFlags) -> Bool {
        guard self.keyCode == keyCode else { return false }
        let relevantMask: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift]
        let incoming = flags.intersection(relevantMask)
        let expected = self.cgEventFlags.intersection(relevantMask)
        return incoming == expected
    }
}

// MARK: - Shortcut Store

class ShortcutStore {
    static let shared = ShortcutStore()

    private let pickColorKey = "shortcut_pickColor"
    private let colorPanelKey = "shortcut_colorPanel"

    // Defaults: Cmd+Shift+P for pick, Cmd+Shift+C for panel
    var pickColorShortcut: KeyShortcut {
        get { load(pickColorKey) ?? KeyShortcut(keyCode: 0x23, modifierFlags: NSEvent.ModifierFlags([.command, .shift]).rawValue) }
        set { save(newValue, forKey: pickColorKey) }
    }

    var colorPanelShortcut: KeyShortcut {
        get { load(colorPanelKey) ?? KeyShortcut(keyCode: 0x08, modifierFlags: NSEvent.ModifierFlags([.command, .shift]).rawValue) }
        set { save(newValue, forKey: colorPanelKey) }
    }

    private func save(_ shortcut: KeyShortcut, forKey key: String) {
        if let data = try? JSONEncoder().encode(shortcut) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private func load(_ key: String) -> KeyShortcut? {
        guard let data = UserDefaults.standard.data(forKey: key),
              let shortcut = try? JSONDecoder().decode(KeyShortcut.self, from: data)
        else { return nil }
        return shortcut
    }
}

// MARK: - Global Hotkey Manager

class GlobalHotkeyManager {
    static let shared = GlobalHotkeyManager()

    var onPickColor: (() -> Void)?
    var onColorPanel: (() -> Void)?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    func start() {
        let eventMask = (1 << CGEventType.keyDown.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventMask),
            callback: { (proxy, type, event, refcon) -> Unmanaged<CGEvent>? in
                guard type == .keyDown else {
                    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                        // Re-enable the tap
                        if let refcon = refcon {
                            let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
                            if let tap = manager.eventTap {
                                CGEvent.tapEnable(tap: tap, enable: true)
                            }
                        }
                    }
                    return Unmanaged.passRetained(event)
                }

                let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
                let flags = event.flags

                let store = ShortcutStore.shared

                if let refcon = refcon {
                    let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(refcon).takeUnretainedValue()

                    if store.pickColorShortcut.matches(keyCode: keyCode, flags: flags) {
                        DispatchQueue.main.async { manager.onPickColor?() }
                        return nil  // consume the event
                    }

                    if store.colorPanelShortcut.matches(keyCode: keyCode, flags: flags) {
                        DispatchQueue.main.async { manager.onColorPanel?() }
                        return nil
                    }
                }

                return Unmanaged.passRetained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            print("Failed to create event tap. Make sure the app has Accessibility permissions.")
            print("Go to System Settings > Privacy & Security > Accessibility and add this app.")
            return
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    func restart() {
        stop()
        start()
    }
}

// MARK: - Shortcut Recorder View

class ShortcutRecorderView: NSView {
    var shortcut: KeyShortcut? {
        didSet { updateLabel() }
    }
    var onShortcutRecorded: ((KeyShortcut) -> Void)?

    private var label: NSTextField!
    private var clearButton: NSButton!
    private var isRecording = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.separatorColor.cgColor

        label = NSTextField(labelWithString: "")
        label.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        clearButton = NSButton(title: "\u{2715}", target: self, action: #selector(clearShortcut))
        clearButton.bezelStyle = .inline
        clearButton.font = NSFont.systemFont(ofSize: 10)
        clearButton.translatesAutoresizingMaskIntoConstraints = false
        clearButton.isHidden = true
        addSubview(clearButton)

        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: clearButton.leadingAnchor, constant: -4),
            clearButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            clearButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            clearButton.widthAnchor.constraint(equalToConstant: 18),
            clearButton.heightAnchor.constraint(equalToConstant: 18),
        ])

        let click = NSClickGestureRecognizer(target: self, action: #selector(startRecording))
        addGestureRecognizer(click)

        updateLabel()
    }

    override var acceptsFirstResponder: Bool { true }

    private func updateLabel() {
        if isRecording {
            label.stringValue = "Press shortcut..."
            label.textColor = .systemOrange
            layer?.borderColor = NSColor.systemOrange.cgColor
            layer?.borderWidth = 2
            clearButton.isHidden = true
        } else if let shortcut = shortcut {
            label.stringValue = shortcut.displayString
            label.textColor = .labelColor
            layer?.borderColor = NSColor.separatorColor.cgColor
            layer?.borderWidth = 1
            clearButton.isHidden = false
        } else {
            label.stringValue = "Click to record"
            label.textColor = .secondaryLabelColor
            layer?.borderColor = NSColor.separatorColor.cgColor
            layer?.borderWidth = 1
            clearButton.isHidden = true
        }
    }

    @objc private func startRecording() {
        isRecording = true
        updateLabel()
        window?.makeFirstResponder(self)
    }

    private func stopRecording() {
        isRecording = false
        updateLabel()
    }

    @objc private func clearShortcut() {
        shortcut = nil
        onShortcutRecorded?(KeyShortcut(keyCode: 0xFFFF, modifierFlags: 0))
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }

        // Escape cancels recording
        if event.keyCode == 53 {
            stopRecording()
            return
        }

        // Require at least one modifier
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard !modifiers.isEmpty else {
            NSSound.beep()
            return
        }

        let recorded = KeyShortcut(keyCode: event.keyCode, modifierFlags: modifiers.rawValue)
        shortcut = recorded
        onShortcutRecorded?(recorded)
        stopRecording()
    }

    override func flagsChanged(with event: NSEvent) {
        // Just consume flag changes during recording
        if isRecording { return }
        super.flagsChanged(with: event)
    }

    override func resignFirstResponder() -> Bool {
        if isRecording { stopRecording() }
        return super.resignFirstResponder()
    }
}

// MARK: - Settings Window Controller

class SettingsWindowController: NSWindowController {
    private var pickRecorder: ShortcutRecorderView!
    private var panelRecorder: ShortcutRecorderView!

    convenience init() {
        let width: CGFloat = 420
        let height: CGFloat = 220

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Settings"
        window.isReleasedWhenClosed = false
        window.center()

        self.init(window: window)
        buildUI(width: width, height: height)
    }

    private func buildUI(width: CGFloat, height: CGFloat) {
        guard let contentView = window?.contentView else { return }

        let padding: CGFloat = 20
        let labelWidth: CGFloat = 150
        let recorderWidth: CGFloat = 200
        let recorderHeight: CGFloat = 30
        let rowSpacing: CGFloat = 20

        // Title
        let title = NSTextField(labelWithString: "Global Keyboard Shortcuts")
        title.font = NSFont.systemFont(ofSize: 15, weight: .semibold)
        title.frame = NSRect(x: padding, y: height - 50, width: width - 2 * padding, height: 22)
        contentView.addSubview(title)

        let subtitle = NSTextField(labelWithString: "Shortcuts work system-wide. Requires Accessibility permission.")
        subtitle.font = NSFont.systemFont(ofSize: 11)
        subtitle.textColor = .secondaryLabelColor
        subtitle.frame = NSRect(x: padding, y: height - 72, width: width - 2 * padding, height: 16)
        contentView.addSubview(subtitle)

        // Row 1: Pick Color
        let y1 = height - 115
        let pickLabel = NSTextField(labelWithString: "Pick Color from Screen:")
        pickLabel.font = NSFont.systemFont(ofSize: 13)
        pickLabel.alignment = .right
        pickLabel.frame = NSRect(x: padding, y: y1, width: labelWidth, height: recorderHeight)
        contentView.addSubview(pickLabel)

        pickRecorder = ShortcutRecorderView(frame: NSRect(x: padding + labelWidth + 10, y: y1, width: recorderWidth, height: recorderHeight))
        pickRecorder.shortcut = ShortcutStore.shared.pickColorShortcut
        pickRecorder.onShortcutRecorded = { shortcut in
            if shortcut.keyCode == 0xFFFF {
                // cleared — set a dummy that won't match
                ShortcutStore.shared.pickColorShortcut = KeyShortcut(keyCode: 0xFFFF, modifierFlags: 0)
            } else {
                ShortcutStore.shared.pickColorShortcut = shortcut
            }
            GlobalHotkeyManager.shared.restart()
        }
        contentView.addSubview(pickRecorder)

        // Row 2: Color Panel
        let y2 = y1 - recorderHeight - rowSpacing
        let panelLabel = NSTextField(labelWithString: "Show Color Panel:")
        panelLabel.font = NSFont.systemFont(ofSize: 13)
        panelLabel.alignment = .right
        panelLabel.frame = NSRect(x: padding, y: y2, width: labelWidth, height: recorderHeight)
        contentView.addSubview(panelLabel)

        panelRecorder = ShortcutRecorderView(frame: NSRect(x: padding + labelWidth + 10, y: y2, width: recorderWidth, height: recorderHeight))
        panelRecorder.shortcut = ShortcutStore.shared.colorPanelShortcut
        panelRecorder.onShortcutRecorded = { shortcut in
            if shortcut.keyCode == 0xFFFF {
                ShortcutStore.shared.colorPanelShortcut = KeyShortcut(keyCode: 0xFFFF, modifierFlags: 0)
            } else {
                ShortcutStore.shared.colorPanelShortcut = shortcut
            }
            GlobalHotkeyManager.shared.restart()
        }
        contentView.addSubview(panelRecorder)

        // Open Accessibility button
        let accessBtn = NSButton(title: "Open Accessibility Settings", target: self, action: #selector(openAccessibility))
        accessBtn.bezelStyle = .rounded
        accessBtn.frame = NSRect(x: padding, y: 15, width: 200, height: 28)
        contentView.addSubview(accessBtn)
    }

    @objc private func openAccessibility() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - App Delegate

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var hexLabel: NSTextField!
    var rgbLabel: NSTextField!
    var currentColor: NSColor = .white
    var window: NSWindow!
    var colorPreviewView: NSView!
    var settingsController: SettingsWindowController?
    var pickColorMenuItem: NSMenuItem!
    var colorPanelMenuItem: NSMenuItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Create menu bar item
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "eyedropper", accessibilityDescription: "Color Picker")
        }

        // Build the menu
        let menu = NSMenu()

        pickColorMenuItem = NSMenuItem(title: "Pick Color from Screen", action: #selector(pickColor), keyEquivalent: "")
        updateMenuItemShortcutDisplay(pickColorMenuItem, shortcut: ShortcutStore.shared.pickColorShortcut)
        menu.addItem(pickColorMenuItem)

        colorPanelMenuItem = NSMenuItem(title: "Show Color Panel", action: #selector(showColorPanel), keyEquivalent: "")
        updateMenuItemShortcutDisplay(colorPanelMenuItem, shortcut: ShortcutStore.shared.colorPanelShortcut)
        menu.addItem(colorPanelMenuItem)

        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Settings...", action: #selector(showSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"))
        statusItem.menu = menu

        // Build the floating result window
        buildResultWindow()

        // Setup global hotkeys
        setupGlobalHotkeys()

        NSApp.setActivationPolicy(.accessory)
    }

    private func updateMenuItemShortcutDisplay(_ item: NSMenuItem, shortcut: KeyShortcut) {
        // Show the shortcut text in the menu item title
        if shortcut.keyCode != 0xFFFF {
            let base = item == pickColorMenuItem ? "Pick Color from Screen" : "Show Color Panel"
            item.title = "\(base)  (\(shortcut.displayString))"
        }
    }

    private func setupGlobalHotkeys() {
        let manager = GlobalHotkeyManager.shared
        manager.onPickColor = { [weak self] in self?.pickColor() }
        manager.onColorPanel = { [weak self] in self?.showColorPanel() }
        manager.start()
    }

    func buildResultWindow() {
        let width: CGFloat = 280
        let height: CGFloat = 200

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Color Picker"
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.center()

        let contentView = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        contentView.wantsLayer = true

        // Color preview
        colorPreviewView = NSView(frame: NSRect(x: 20, y: height - 90, width: width - 40, height: 60))
        colorPreviewView.wantsLayer = true
        colorPreviewView.layer?.backgroundColor = NSColor.white.cgColor
        colorPreviewView.layer?.cornerRadius = 10
        colorPreviewView.layer?.borderWidth = 1
        colorPreviewView.layer?.borderColor = NSColor.separatorColor.cgColor
        contentView.addSubview(colorPreviewView)

        // Hex label
        hexLabel = NSTextField(labelWithString: "#FFFFFF")
        hexLabel.frame = NSRect(x: 20, y: height - 130, width: width - 40, height: 24)
        hexLabel.font = NSFont.monospacedSystemFont(ofSize: 20, weight: .bold)
        hexLabel.alignment = .center
        contentView.addSubview(hexLabel)

        // RGB label
        rgbLabel = NSTextField(labelWithString: "rgb(255, 255, 255)")
        rgbLabel.frame = NSRect(x: 20, y: height - 155, width: width - 40, height: 18)
        rgbLabel.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        rgbLabel.textColor = .secondaryLabelColor
        rgbLabel.alignment = .center
        contentView.addSubview(rgbLabel)

        // Copy Hex button
        let copyHexBtn = NSButton(title: "Copy Hex", target: self, action: #selector(copyHex))
        copyHexBtn.frame = NSRect(x: 20, y: 15, width: 115, height: 32)
        copyHexBtn.bezelStyle = .rounded
        contentView.addSubview(copyHexBtn)

        // Copy RGB button
        let copyRGBBtn = NSButton(title: "Copy RGB", target: self, action: #selector(copyRGB))
        copyRGBBtn.frame = NSRect(x: 145, y: 15, width: 115, height: 32)
        copyRGBBtn.bezelStyle = .rounded
        contentView.addSubview(copyRGBBtn)

        window.contentView = contentView
    }

    func updateUI(with color: NSColor) {
        guard let rgb = color.usingColorSpace(.sRGB) else { return }
        currentColor = rgb

        let r = Int(round(rgb.redComponent * 255))
        let g = Int(round(rgb.greenComponent * 255))
        let b = Int(round(rgb.blueComponent * 255))

        let hex = String(format: "#%02X%02X%02X", r, g, b)
        let rgbStr = "rgb(\(r), \(g), \(b))"

        hexLabel.stringValue = hex
        rgbLabel.stringValue = rgbStr
        colorPreviewView.layer?.backgroundColor = rgb.cgColor

        // Adjust border for dark colors
        let luminance = 0.299 * rgb.redComponent + 0.587 * rgb.greenComponent + 0.114 * rgb.blueComponent
        colorPreviewView.layer?.borderColor = luminance < 0.5 ? NSColor.white.withAlphaComponent(0.3).cgColor : NSColor.separatorColor.cgColor

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Actions

    @objc func pickColor() {
        let sampler = NSColorSampler()
        sampler.show { [weak self] selectedColor in
            guard let self = self, let color = selectedColor else { return }
            self.updateUI(with: color)
        }
    }

    @objc func showColorPanel() {
        let panel = NSColorPanel.shared
        panel.setTarget(self)
        panel.setAction(#selector(colorPanelChanged(_:)))
        panel.isContinuous = true
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func colorPanelChanged(_ sender: NSColorPanel) {
        updateUI(with: sender.color)
    }

    @objc func showSettings() {
        if settingsController == nil {
            settingsController = SettingsWindowController()
        }
        settingsController?.showWindow(nil)
        settingsController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func copyHex() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(hexLabel.stringValue, forType: .string)
        flashCopied(hexLabel)
    }

    @objc func copyRGB() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(rgbLabel.stringValue, forType: .string)
        flashCopied(rgbLabel)
    }

    func flashCopied(_ label: NSTextField) {
        let original = label.stringValue
        label.stringValue = "Copied!"
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            label.stringValue = original
        }
    }

    @objc func quitApp() {
        GlobalHotkeyManager.shared.stop()
        NSApp.terminate(nil)
    }
}

// MARK: - Launch

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
