import AntiDubCore
import ApplicationServices
import Cocoa
import Foundation
import ServiceManagement

private let chatterWindowDefaultsKey = "chatterWindowMilliseconds"
private let spaceChatterWindowDefaultsKey = "spaceChatterWindowMilliseconds"
private let defaultChatterWindowMilliseconds = 35.0
private let defaultSpaceChatterWindowMilliseconds = 80.0
private let minimumChatterWindowMilliseconds = 15.0
private let maximumChatterWindowMilliseconds = 120.0
private let spaceKeyCode: Int64 = 49

private func clampedChatterWindow(_ value: Double) -> Double {
    min(max(value, minimumChatterWindowMilliseconds), maximumChatterWindowMilliseconds)
}

private func clampedSpaceChatterWindow(_ value: Double) -> Double {
    min(max(value, minimumChatterWindowMilliseconds), maximumChatterWindowMilliseconds)
}

final class AntiDubController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let statusMenuItem = NSMenuItem(title: "AntiDub", action: nil, keyEquivalent: "")
    private let enabledMenuItem = NSMenuItem(title: "Включено", action: #selector(toggleEnabled), keyEquivalent: "")
    private let slider = NSSlider(value: defaultChatterWindowMilliseconds, minValue: minimumChatterWindowMilliseconds, maxValue: maximumChatterWindowMilliseconds, target: nil, action: nil)
    private let valueLabel = NSTextField(labelWithString: "")
    private let spaceSlider = NSSlider(value: defaultSpaceChatterWindowMilliseconds, minValue: minimumChatterWindowMilliseconds, maxValue: maximumChatterWindowMilliseconds, target: nil, action: nil)
    private let spaceValueLabel = NSTextField(labelWithString: "")
    private let resetMenuItem = NSMenuItem(title: "Сбросить статистику", action: #selector(resetStatistics), keyEquivalent: "")
    private let launchAtLoginMenuItem = NSMenuItem(title: "Запускать при входе", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
    private let quitMenuItem = NSMenuItem(title: "Выйти", action: #selector(quit), keyEquivalent: "q")

    private var filter = KeyDebounceFilter()
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var watchdogTimer: Timer?
    private var statusRefreshWorkItem: DispatchWorkItem?
    private var enabled = true
    private var eventTapAvailable = false
    private var lastError: String?
    private var didPromptForAccessibility = false

    private var chatterWindowMilliseconds: Double {
        get {
            let value = UserDefaults.standard.object(forKey: chatterWindowDefaultsKey) as? Double
            return clampedChatterWindow(value ?? defaultChatterWindowMilliseconds)
        }
        set {
            let value = clampedChatterWindow(newValue)
            UserDefaults.standard.set(value, forKey: chatterWindowDefaultsKey)
            filter.configuration.chatterWindow = value / 1_000.0
        }
    }

    private var spaceChatterWindowMilliseconds: Double {
        get {
            let value = UserDefaults.standard.object(forKey: spaceChatterWindowDefaultsKey) as? Double
            return clampedSpaceChatterWindow(value ?? defaultSpaceChatterWindowMilliseconds)
        }
        set {
            let value = clampedSpaceChatterWindow(newValue)
            UserDefaults.standard.set(value, forKey: spaceChatterWindowDefaultsKey)
            filter.configuration.keyChatterWindows[spaceKeyCode] = value / 1_000.0
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        configureStatusItem()
        configureMenu()
        filter.configuration.chatterWindow = chatterWindowMilliseconds / 1_000.0
        filter.configuration.keyChatterWindows[spaceKeyCode] = spaceChatterWindowMilliseconds / 1_000.0
        promptForAccessibilityIfNeeded()
        refreshStatus()
        startEventTap()
        startWatchdog()
    }

    func applicationWillTerminate(_ notification: Notification) {
        watchdogTimer?.invalidate()
        stopEventTap()
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        updateStatusIndicator(active: true)
        button.toolTip = "AntiDub: подавление двойных нажатий клавиатуры"
    }

    private func configureMenu() {
        enabledMenuItem.target = self
        resetMenuItem.target = self
        launchAtLoginMenuItem.target = self
        quitMenuItem.target = self

        slider.target = self
        slider.action = #selector(chatterWindowChanged(_:))
        slider.isContinuous = true
        slider.widthAnchor.constraint(equalToConstant: 190).isActive = true
        valueLabel.alignment = .right
        valueLabel.setContentHuggingPriority(.required, for: .horizontal)

        spaceSlider.target = self
        spaceSlider.action = #selector(spaceChatterWindowChanged(_:))
        spaceSlider.isContinuous = true
        spaceSlider.widthAnchor.constraint(equalToConstant: 190).isActive = true
        spaceValueLabel.alignment = .right
        spaceValueLabel.setContentHuggingPriority(.required, for: .horizontal)

        let thresholdRow = NSStackView(views: [slider, valueLabel])
        thresholdRow.orientation = .horizontal
        thresholdRow.alignment = .centerY
        thresholdRow.spacing = 8
        let spaceRow = NSStackView(views: [spaceSlider, spaceValueLabel])
        spaceRow.orientation = .horizontal
        spaceRow.alignment = .centerY
        spaceRow.spacing = 8
        let regularContainer = NSView()
        thresholdRow.translatesAutoresizingMaskIntoConstraints = false
        regularContainer.addSubview(thresholdRow)
        NSLayoutConstraint.activate([
            thresholdRow.leadingAnchor.constraint(equalTo: regularContainer.leadingAnchor, constant: 12),
            thresholdRow.trailingAnchor.constraint(equalTo: regularContainer.trailingAnchor, constant: -12),
            thresholdRow.topAnchor.constraint(equalTo: regularContainer.topAnchor, constant: 4),
            thresholdRow.bottomAnchor.constraint(equalTo: regularContainer.bottomAnchor, constant: -4)
        ])

        let spaceContainer = NSView()
        spaceRow.translatesAutoresizingMaskIntoConstraints = false
        spaceContainer.addSubview(spaceRow)
        NSLayoutConstraint.activate([
            spaceRow.leadingAnchor.constraint(equalTo: spaceContainer.leadingAnchor, constant: 12),
            spaceRow.trailingAnchor.constraint(equalTo: spaceContainer.trailingAnchor, constant: -12),
            spaceRow.topAnchor.constraint(equalTo: spaceContainer.topAnchor, constant: 4),
            spaceRow.bottomAnchor.constraint(equalTo: spaceContainer.bottomAnchor, constant: -8)
        ])

        let thresholdMenuItem = NSMenuItem()
        thresholdMenuItem.title = "Окно подавления дребезга"
        thresholdMenuItem.submenu = NSMenu()
        let hintMenuItem = NSMenuItem(title: "Подавлять повторные нажатия в пределах:", action: nil, keyEquivalent: "")
        hintMenuItem.isEnabled = false
        thresholdMenuItem.submenu?.addItem(hintMenuItem)
        thresholdMenuItem.submenu?.addItem(NSMenuItem.separator())
        let regularLabel = NSMenuItem(title: "Обычные клавиши", action: nil, keyEquivalent: "")
        regularLabel.isEnabled = false
        thresholdMenuItem.submenu?.addItem(regularLabel)
        let regularViewItem = NSMenuItem()
        regularViewItem.view = regularContainer
        thresholdMenuItem.submenu?.addItem(regularViewItem)
        let spaceLabel = NSMenuItem(title: "Пробел", action: nil, keyEquivalent: "")
        spaceLabel.isEnabled = false
        thresholdMenuItem.submenu?.addItem(spaceLabel)
        let thresholdViewItem = NSMenuItem()
        thresholdViewItem.view = spaceContainer
        thresholdMenuItem.submenu?.addItem(thresholdViewItem)

        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(statusMenuItem)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(enabledMenuItem)
        menu.addItem(thresholdMenuItem)
        menu.addItem(resetMenuItem)
        menu.addItem(launchAtLoginMenuItem)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(quitMenuItem)
        statusItem.menu = menu

        slider.doubleValue = chatterWindowMilliseconds
        spaceSlider.doubleValue = spaceChatterWindowMilliseconds
        updateThresholdLabels()
    }

    func menuWillOpen(_ menu: NSMenu) {
        enabledMenuItem.state = enabled ? .on : .off
        updateLaunchAtLoginMenu()
        slider.doubleValue = chatterWindowMilliseconds
        spaceSlider.doubleValue = spaceChatterWindowMilliseconds
        updateThresholdLabels()
        refreshStatus()
    }

    @objc private func toggleEnabled() {
        enabled.toggle()
        enabledMenuItem.state = enabled ? .on : .off
        filter.reset()
        refreshStatus()
    }

    @objc private func chatterWindowChanged(_ sender: NSSlider) {
        chatterWindowMilliseconds = sender.doubleValue
        updateThresholdLabels()
    }

    @objc private func spaceChatterWindowChanged(_ sender: NSSlider) {
        spaceChatterWindowMilliseconds = sender.doubleValue
        updateThresholdLabels()
    }

    @objc private func resetStatistics() {
        filter.reset()
        refreshStatus()
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            lastError = error.localizedDescription
            refreshStatus()
        }
        updateLaunchAtLoginMenu()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func updateThresholdLabels() {
        valueLabel.stringValue = "\(Int(chatterWindowMilliseconds.rounded())) мс"
        spaceValueLabel.stringValue = "\(Int(spaceChatterWindowMilliseconds.rounded())) мс"
        statusMenuItem.title = "AntiDub"
    }

    private func updateLaunchAtLoginMenu() {
        switch SMAppService.mainApp.status {
        case .enabled:
            launchAtLoginMenuItem.state = .on
            launchAtLoginMenuItem.title = "Запускать при входе"
        case .requiresApproval:
            launchAtLoginMenuItem.state = .off
            launchAtLoginMenuItem.title = "Запускать при входе (разрешите в Настройках)"
        default:
            launchAtLoginMenuItem.state = .off
            launchAtLoginMenuItem.title = "Запускать при входе"
        }
    }

    private func startEventTap() {
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: eventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            eventTapAvailable = false
            lastError = "Нет доступа к Apple Events / Accessibility"
            refreshStatus()
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        eventTap = tap
        runLoopSource = source
        eventTapAvailable = true
        lastError = nil
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        refreshStatus()
    }

    private func promptForAccessibilityIfNeeded() {
        guard !AXIsProcessTrusted(), !didPromptForAccessibility else { return }
        didPromptForAccessibility = true
        let options = ["AXTrustedCheckOptionPrompt" as CFString: true as CFBoolean]
        AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    private func stopEventTap() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        eventTapAvailable = false
    }

    fileprivate func ensureEventTapRunning() {
        if !eventTapAvailable || eventTap == nil {
            startEventTap()
        } else if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
    }

    private func startWatchdog() {
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            self?.ensureEventTapRunning()
        }
        watchdogTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func refreshStatus() {
        if !eventTapAvailable {
            updateStatusIndicator(active: false, suffix: "!")
            statusItem.button?.toolTip = "AntiDub: нужно разрешение Accessibility. \(lastError ?? "")"
            statusMenuItem.title = "Статус: нет разрешения Accessibility"
            return
        }

        if !enabled {
            updateStatusIndicator(active: false, suffix: "–")
            statusItem.button?.toolTip = "AntiDub: фильтр выключен"
            statusMenuItem.title = "Статус: выключено"
            return
        }

        updateStatusIndicator(active: true)
        statusItem.button?.toolTip = "AntiDub: фильтр активен"
        let statistics = filter.statistics
        statusMenuItem.title = "События: \(statistics.observedKeyDowns), подавлено: \(statistics.suppressedKeyDowns), пробел: \(statistics.suppressedSpaceKeyDowns)/\(statistics.observedSpaceKeyDowns)"
    }

    private func updateStatusIndicator(active: Bool, suffix: String = "") {
        guard let button = statusItem.button else { return }

        if let image = Bundle.main.image(forResource: "MenuBarIcon") {
            image.isTemplate = true
            image.size = NSSize(width: 18, height: 18)
            button.image = image
            button.imagePosition = .imageLeading
            button.title = suffix
        } else {
            button.image = nil
            button.title = active ? "AD" : "AD\(suffix)"
        }
    }
}

private func eventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else {
        return Unmanaged.passUnretained(event)
    }

    let controller = Unmanaged<AntiDubController>.fromOpaque(refcon).takeUnretainedValue()

    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        controller.ensureEventTapRunning()
        return Unmanaged.passUnretained(event)
    }

    guard type == .keyDown || type == .keyUp else {
        return Unmanaged.passUnretained(event)
    }

    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
    let isKeyDown = type == .keyDown
    let isAutorepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
    let eventTimestamp = event.timestamp
    let timestampNanos = eventTimestamp > 0 ? eventTimestamp : DispatchTime.now().uptimeNanoseconds

    let decision = controller.process(
        keyCode: keyCode,
        isKeyDown: isKeyDown,
        isAutorepeat: isAutorepeat,
        timestampNanos: timestampNanos
    )

    guard decision == .suppress else {
        return Unmanaged.passUnretained(event)
    }

    return nil
}

private extension AntiDubController {
    func process(
        keyCode: Int64,
        isKeyDown: Bool,
        isAutorepeat: Bool,
        timestampNanos: UInt64
    ) -> KeyDecision {
        guard enabled else { return .pass }
        let decision = filter.process(
            keyCode: keyCode,
            isKeyDown: isKeyDown,
            isAutorepeat: isAutorepeat,
            timestampNanos: timestampNanos
        )
        if decision == .suppress {
            scheduleStatusRefresh()
        }
        return decision
    }

    func scheduleStatusRefresh() {
        statusRefreshWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.refreshStatus()
        }
        statusRefreshWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: workItem)
    }
}

private let application = NSApplication.shared
private let delegate = AntiDubController()
application.delegate = delegate
application.run()
