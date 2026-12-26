import AppKit
@preconcurrency import ApplicationServices
import OSLog
import QuartzCore
import SwiftMosCore

enum LegacyMos {
    static let bundleIdentifier = "com.caldis.Mos"

    static var running: [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).filter { !$0.isTerminated }
    }
}

@MainActor
final class ScrollEngine: NSObject {
    private static let systemSettingsBundleID = "com.apple.systempreferences"
    private static let permissionLog = Logger(subsystem: ScrollConfiguration.bundleIdentifier, category: "permissions")

    static var hasScrollPermission: Bool { readRuntime().hasPermission }

    private static func readRuntime(legacyConflict: Bool = false) -> ScrollRuntime {
        // A full-control grant can register with Accessibility while PostEvent preflight stays false.
        ScrollRuntime(
            accessibilityTrusted: AXIsProcessTrusted(),
            postEventAllowed: CGPreflightPostEventAccess(),
            legacyConflict: legacyConflict
        )
    }

    private struct ScrollOrigin {
        let screen: NSScreen
        let flags: CGEventFlags
        let pid: pid_t?
    }

    private var config: ScrollConfiguration
    private(set) var runtime = ScrollRuntime()
    var onRuntimeChange: ((ScrollRuntime) -> Void)?

    private var started = false
    private var scrollTap: EventTap?
    private var clickTap: EventTap?
    private var permissionTimer: Timer?
    private var legacyPID: pid_t?
    private var legacyExitMonitor: DispatchSourceProcess?
    private var frontmost: NSRunningApplication?

    private var physics = SmoothScrollPhysics()
    private let scrollEventSource = WheelEvent.makeScrollEventSource()
    private var origin: ScrollOrigin?
    private var displayLink: CADisplayLink?
    private var lastFrame: CFTimeInterval?

    init(config: ScrollConfiguration) {
        self.config = config
    }

    func start() {
        started = true
        frontmost = NSWorkspace.shared.frontmostApplication
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(appActivated), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        workspace.addObserver(self, selector: #selector(appListChanged(_:)), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        workspace.addObserver(self, selector: #selector(appListChanged(_:)), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        workspace.addObserver(self, selector: #selector(wokeUp), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        refresh()
    }

    func stop() {
        started = false
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        permissionTimer?.invalidate()
        permissionTimer = nil
        watchLegacyExit(of: nil)
        removeTaps()
    }

    func update(_ config: ScrollConfiguration) {
        let needsTapChanged = self.config.needsEventTap != config.needsEventTap
        self.config = config
        cancelMotion()
        if needsTapChanged { refresh() }
    }

    func requestAccessibility() {
        // The return value reflects current trust, not the result of the asynchronous
        // prompt. Do not follow it with a second request for event posting.
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        refresh()
    }

    func refresh(excludingLegacyPID exitedPID: pid_t? = nil) {
        guard started else { return }
        let legacy = LegacyMos.running.first { $0.processIdentifier != exitedPID }
        var current = Self.readRuntime(legacyConflict: legacy != nil)
        watchLegacyExit(of: legacy?.processIdentifier)
        updatePermissionTimer(trusted: current.hasPermission)

        if current.canInstallTap && config.needsEventTap {
            if scrollTap?.isValid != true {
                removeTaps()
                installTaps()
            } else if let clickTap, !clickTap.isValid {
                clickTap.remove()
                self.clickTap = installClickTap()
            }
            scrollTap?.enable()
            clickTap?.enable()
        } else {
            removeTaps()
        }

        current.tapActive = scrollTap?.isEnabled == true
        guard runtime != current else { return }
        runtime = current
        onRuntimeChange?(current)
    }

    private func watchLegacyExit(of pid: pid_t?) {
        guard legacyPID != pid else { return }
        legacyExitMonitor?.cancel()
        legacyExitMonitor = nil
        legacyPID = pid
        guard let pid else { return }

        let monitor = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        monitor.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.legacyPID == pid else { return }
                self.refresh(excludingLegacyPID: pid)
            }
        }
        legacyExitMonitor = monitor
        monitor.activate()
    }

    private func updatePermissionTimer(trusted: Bool) {
        if trusted {
            permissionTimer?.invalidate()
            permissionTimer = nil
            return
        }

        let interval: TimeInterval = frontmost?.bundleIdentifier == Self.systemSettingsBundleID ? 0.25 : 2
        guard permissionTimer?.timeInterval != interval else { return }
        permissionTimer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = interval * 0.075
        RunLoop.main.add(timer, forMode: .common)
        permissionTimer = timer
    }

    private func installTaps() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        let accessibilityTrusted = AXIsProcessTrusted()
        let postEventAllowed = CGPreflightPostEventAccess()
        let listenEventAllowed = CGPreflightListenEventAccess()
        scrollTap = EventTap(options: .defaultTap,
                             mask: CGEventMask(1 << CGEventType.scrollWheel.rawValue), context: context)
        Self.permissionLog.notice(
            "Scroll tap enabled=\(self.scrollTap?.isEnabled == true) accessibilityTrusted=\(accessibilityTrusted) postEventAllowed=\(postEventAllowed) listenEventAllowed=\(listenEventAllowed)"
        )
        if scrollTap != nil { clickTap = installClickTap() }
    }

    private func installClickTap() -> EventTap? {
        let context = Unmanaged.passUnretained(self).toOpaque()
        let clicks: [CGEventType] = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = clicks.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        if CGPreflightListenEventAccess(), let listener = EventTap(options: .listenOnly, mask: mask, context: context) {
            Self.permissionLog.notice("Click tap enabled=\(listener.isEnabled) mode=listenOnly")
            return listener
        }
        // The callback forwards clicks unchanged when using a modifying tap to cancel inertia.
        let fallback = EventTap(options: .defaultTap, mask: mask, context: context)
        Self.permissionLog.notice("Click tap listenOnlyEnabled=false defaultTapEnabled=\(fallback?.isEnabled == true)")
        return fallback
    }

    private func removeTaps() {
        cancelMotion()
        scrollTap?.remove()
        clickTap?.remove()
        scrollTap = nil
        clickTap = nil
    }

    fileprivate func consumes(_ type: CGEventType, event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            cancelMotion()
            refresh()
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            cancelMotion()
        case .scrollWheel:
            return handleScroll(event)
        default:
            break
        }
        return false
    }

    private func handleScroll(_ event: CGEvent) -> Bool {
        switch WheelEvent.classify(event) {
        case .synthetic:
            return false
        case .continuous:
            if displayLink != nil { cancelMotion() }
            return false
        case .discrete:
            break
        }

        let pid = pid_t(clamping: event.getIntegerValueField(.eventTargetUnixProcessID))
        let target = pid > 0 && pid != frontmost?.processIdentifier
            ? NSRunningApplication(processIdentifier: pid) ?? frontmost
            : frontmost
        let behavior = config.behavior(for: target?.bundleIdentifier, flags: event.flags)
        guard behavior.smooth,
              let screen = NSScreen.screens.first(where: { $0.frame.contains(event.unflippedLocation) }) ?? NSScreen.main else {
            cancelMotion()
            WheelEvent.transformDiscrete(event, behavior: behavior)
            return false
        }

        let detents = WheelEvent.detents(of: event, precision: config.precision)
        guard !detents.isZero else { return false }
        let delta = behavior.transform(detents)
        if let origin, origin.pid != target?.processIdentifier || origin.screen != screen || origin.flags != behavior.outputFlags {
            cancelMotion()
        }
        physics.enqueue(delta, step: config.step, speed: config.speed, dash: behavior.dash)
        if !physics.isSettled {
            origin = ScrollOrigin(screen: screen, flags: behavior.outputFlags, pid: target?.processIdentifier)
            startDisplayLink(on: screen)
        }
        return true
    }

    private func startDisplayLink(on screen: NSScreen) {
        guard displayLink == nil else { return }
        let link = screen.displayLink(target: self, selector: #selector(drawFrame(_:)))
        displayLink = link
        link.add(to: .main, forMode: .common)
    }

    @objc private func drawFrame(_ link: CADisplayLink) {
        guard let origin else {
            cancelMotion()
            return
        }
        let elapsed = lastFrame.map { link.timestamp - $0 } ?? (link.targetTimestamp - link.timestamp)
        lastFrame = link.timestamp
        let delta = physics.advance(by: min(elapsed, 0.1), duration: config.duration, precision: config.precision)
        WheelEvent.pixelEvent(delta, source: scrollEventSource, flags: origin.flags)?.post(tap: .cgSessionEventTap)
        if physics.isSettled { cancelMotion() }
    }

    private func cancelMotion() {
        physics.cancel()
        origin = nil
        lastFrame = nil
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private nonisolated func appActivated() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let current = NSWorkspace.shared.frontmostApplication
            let wasInSettings = self.frontmost?.bundleIdentifier == Self.systemSettingsBundleID
            if current?.processIdentifier != self.frontmost?.processIdentifier { self.cancelMotion() }
            self.frontmost = current
            if !self.runtime.hasPermission || wasInSettings { self.refresh() }
        }
    }

    @objc private nonisolated func appListChanged(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.bundleIdentifier == LegacyMos.bundleIdentifier else { return }
        DispatchQueue.main.async { [weak self] in self?.refresh() }
    }

    @objc private nonisolated func wokeUp() {
        DispatchQueue.main.async { [weak self] in
            self?.cancelMotion()
            self?.refresh()
        }
    }

    @objc private func screensChanged() {
        cancelMotion()
    }
}

@MainActor
private struct EventTap {
    private let port: CFMachPort
    private let source: CFRunLoopSource

    init?(options: CGEventTapOptions, mask: CGEventMask, context: UnsafeMutableRawPointer) {
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                           options: options, eventsOfInterest: mask,
                                           callback: handleEvent, userInfo: context) else { return nil }
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            return nil
        }
        self.port = port
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    var isValid: Bool { CFMachPortIsValid(port) }
    var isEnabled: Bool { CGEvent.tapIsEnabled(tap: port) }

    func enable() {
        if !isEnabled { CGEvent.tapEnable(tap: port, enable: true) }
    }

    func remove() {
        CGEvent.tapEnable(tap: port, enable: false)
        CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        CFMachPortInvalidate(port)
    }
}

private func handleEvent(
    _: CGEventTapProxy, type: CGEventType, event: CGEvent, context: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let context else { return Unmanaged.passUnretained(event) }
    let engine = Unmanaged<ScrollEngine>.fromOpaque(context).takeUnretainedValue()
    // The tap's Mach port sources are registered on the main run loop.
    nonisolated(unsafe) let mainRunLoopEvent = event
    let consumed = MainActor.assumeIsolated { engine.consumes(type, event: mainRunLoopEvent) }
    return consumed ? nil : Unmanaged.passUnretained(event)
}
