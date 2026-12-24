// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Ventura compatibility shims for the unofficial Intel fork
// ("SaintBar for Intel Mac", deployment target macOS 13.0; upstream
// requires macOS 14). Every helper here follows the same rule: on
// macOS 14+ it forwards to the exact upstream API so behaviour is
// identical to upstream, and on Ventura it falls back to the closest
// macOS 13 equivalent or a visual no-op. Call sites use the `13`
// suffix instead of shadowing the SwiftUI names, which would be
// ambiguous against the newer SDK and recursive inside this file.
// If the deployment target ever rises to 14, delete this file and
// rename the `13` call sites back.

import AppKit
import AVFoundation
import CoreMedia
import CoreVideo
import EventKit
import QuartzCore
import ScreenCaptureKit
import SwiftUI
import VideoToolbox

// MARK: - onChange (macOS 14 two-parameter / zero-parameter forms)

extension View {
    /// Replacement for `onChange(of:initial:_:)` (macOS 14) at
    /// deployment target 13. The old value is tracked in `@State`
    /// inside the modifier; see `OnChange13Modifier`.
    func onChange13<Value: Equatable>(of value: Value, initial: Bool = false,
                                      action: @escaping (Value, Value) -> Void) -> some View {
        modifier(OnChange13Modifier(value: value, initial: initial, action: action))
    }

    /// Zero-parameter variant of `onChange13`. A separate name, not an
    /// overload: a closure without a parameter list could convert to
    /// either arity, which would make overload resolution ambiguous.
    func onChange13Void<Value: Equatable>(of value: Value, initial: Bool = false,
                                          action: @escaping () -> Void) -> some View {
        onChange13(of: value, initial: initial) { _, _ in action() }
    }
}

private struct OnChange13Modifier<Value: Equatable>: ViewModifier {
    let value: Value
    let initial: Bool
    let action: (Value, Value) -> Void
    @State private var previous: Value
    @State private var didRunInitial = false

    init(value: Value, initial: Bool, action: @escaping (Value, Value) -> Void) {
        self.value = value
        self.initial = initial
        self.action = action
        _previous = State(initialValue: value)
    }

    func body(content: Content) -> some View {
        content
            // The macOS 11 form. It is deprecated in the macOS 14 SDK,
            // but that deprecation does not fire at deployment 13.
            // This is the one `.onChange(` allowed to remain in the
            // tree outside comments.
            .onChange(of: value) { newValue in
                let oldValue = previous
                previous = newValue
                action(oldValue, newValue)
            }
            .onAppear {
                // `initial: true` semantics: run once when the view
                // first appears, with old == new == the current value.
                // The flag lives in `@State`, so it resets with the
                // view's identity and survives disappear/reappear.
                guard initial, !didRunInitial else { return }
                didRunInitial = true
                previous = value
                action(value, value)
            }
    }
}

// MARK: - Animation presets (macOS 14 spring model)

extension Animation {
    /// `Animation.smooth(duration:extraBounce:)` is macOS 14. Ventura
    /// approximates it with a critically damped response spring, which
    /// keeps the no-overshoot feel and roughly the same duration.
    static func smooth13(duration: Double = 0.5, extraBounce: Double = 0) -> Animation {
        if #available(macOS 14, *) {
            return .smooth(duration: duration, extraBounce: extraBounce)
        }
        return .spring(response: duration, dampingFraction: 1.0 - extraBounce)
    }

    /// `Animation.spring(duration:bounce:)` is macOS 14. Ventura maps
    /// bounce onto the damping fraction: 0 stays critically damped,
    /// a positive bounce overshoots a little.
    static func spring13(duration: Double = 0.5, bounce: Double = 0) -> Animation {
        if #available(macOS 14, *) {
            return .spring(duration: duration, bounce: bounce)
        }
        return .spring(response: duration, dampingFraction: 1.0 - bounce)
    }
}

extension AnyTransition {
    /// `.blurReplace` is a macOS 14 `Transition`, not an `AnyTransition`
    /// member, so it cannot be returned here; cross-fade instead.
    static var blurReplace13: AnyTransition { .opacity }
}

/// `withAnimation(_:completionCriteria:completion:)` is macOS 14.
/// Ventura has no animation completion, so the completion is scheduled
/// after the nominal duration of the animations this is used with
/// (0.38 s spring / shorter ease-in). Callers guard with a generation
/// token, so a slightly early or late completion is harmless. A nil
/// animation completes on the next run-loop turn, matching the
/// logically-complete-immediately behaviour upstream.
func withAnimation13(_ animation: Animation?,
                     _ body: () -> Void,
                     completion: @escaping () -> Void) {
    if #available(macOS 14, *) {
        withAnimation(animation, completionCriteria: .logicallyComplete, body, completion: completion)
    } else {
        withAnimation(animation, body)
        DispatchQueue.main.asyncAfter(deadline: .now() + (animation == nil ? 0 : 0.4),
                                      execute: completion)
    }
}

// MARK: - Symbol effects (macOS 14)

/// The only direct symbol effects upstream uses. `SymbolEffectOptions`
/// is itself macOS 14, so its values are expressed as plain parameters
/// here instead of leaking the type into call sites.
enum SymbolEffect13 {
    case bounce
    case variableColorIterative(reversing: Bool)
}

extension View {
    /// Indefinite-effect form (`isActive:`), used for the variable
    /// colour activity indicators. Ventura leaves the symbol static:
    /// the activity indication is lost there, nothing else changes.
    /// `.bounce` is a discrete effect and has no `isActive` form
    /// upstream either, so it is a no-op in this variant.
    @ViewBuilder
    func symbolEffect13(_ effect: SymbolEffect13,
                        repeating: Bool = false,
                        isActive: Bool = true) -> some View {
        if #available(macOS 14, *) {
            switch effect {
            case .bounce:
                self
            case .variableColorIterative(let reversing):
                if reversing {
                    symbolEffect(.variableColor.iterative.reversing,
                                 options: repeating ? .repeating : .nonRepeating,
                                 isActive: isActive)
                } else {
                    symbolEffect(.variableColor.iterative,
                                 options: repeating ? .repeating : .nonRepeating,
                                 isActive: isActive)
                }
            }
        } else {
            self
        }
    }

    /// Discrete-effect form (`value:`), used for `.bounce`. Ventura
    /// leaves the symbol static. `.variableColorIterative` is an
    /// indefinite effect and has no `value` form upstream either, so
    /// it is a no-op in this variant.
    @ViewBuilder
    func symbolEffect13<Value: Equatable>(_ effect: SymbolEffect13,
                                          speed: Double = 1,
                                          value: Value) -> some View {
        if #available(macOS 14, *) {
            switch effect {
            case .bounce:
                symbolEffect(.bounce, options: .speed(speed), value: value)
            case .variableColorIterative:
                self
            }
        } else {
            self
        }
    }

    /// `.contentTransition(.symbolEffect(.replace))` is macOS 14;
    /// Ventura cross-fades the glyph with `.opacity` (macOS 13).
    @ViewBuilder
    func symbolReplaceTransition13() -> some View {
        if #available(macOS 14, *) {
            contentTransition(.symbolEffect(.replace))
        } else {
            contentTransition(.opacity)
        }
    }
}

// MARK: - Keyboard focus and key presses (macOS 14)

/// The only keys upstream handles through SwiftUI's `onKeyPress`.
enum KeyPress13 {
    case space
    case upArrow
    case downArrow

    var keyCode: UInt16 {
        switch self {
        case .space: return 49
        case .upArrow: return 126
        case .downArrow: return 125
        }
    }
}

extension View {
    /// `.focusable(interactions: .edit)` is macOS 14; Ventura gets
    /// plain keyboard focus without the edit interaction.
    @ViewBuilder
    func focusable13Edit() -> some View {
        if #available(macOS 14, *) {
            focusable(interactions: .edit)
        } else {
            focusable()
        }
    }

    /// `onKeyPress` is macOS 14. Ventura installs a local key monitor
    /// that only fires while this view holds keyboard focus and
    /// swallows the event, mirroring `KeyPress.Result.handled`.
    @ViewBuilder
    func onKeyPress13(_ key: KeyPress13, action: @escaping () -> Void) -> some View {
        if #available(macOS 14, *) {
            switch key {
            case .space:
                onKeyPress(.space) { action(); return .handled }
            case .upArrow:
                onKeyPress(.upArrow) { action(); return .handled }
            case .downArrow:
                onKeyPress(.downArrow) { action(); return .handled }
            }
        } else {
            modifier(KeyPress13Monitor(key: key, action: action))
        }
    }

    /// `.toolbar(removing: .sidebarToggle)` is macOS 14; Ventura has
    /// no equivalent, so the sidebar toggle may appear there. That is
    /// cosmetic (the columns are fixed), and toolbar bridging into an
    /// AppKit-hosted window is weak on Ventura anyway.
    @ViewBuilder
    func toolbarRemovingSidebarToggle13() -> some View {
        if #available(macOS 14, *) {
            toolbar(removing: .sidebarToggle)
        } else {
            self
        }
    }
}

/// Reference box so the event-monitor closure always sees the latest
/// action and focus state instead of the copies captured when the
/// monitor was installed. Only touched on the main thread: SwiftUI
/// body evaluation, `onAppear`/`onDisappear`, and local event monitors
/// all run there.
private final class KeyPress13State {
    var action: () -> Void = {}
    var focused = false
    var monitor: Any?
}

private struct KeyPress13Monitor: ViewModifier {
    let key: KeyPress13
    let action: () -> Void
    @FocusState private var focused: Bool
    @State private var state = KeyPress13State()

    func body(content: Content) -> some View {
        // Keep the box current; assigning to a class property does not
        // invalidate the view, unlike writing `@State` here would.
        state.action = action
        return content
            .focused($focused)
            .onChange13(of: focused) { _, isFocused in
                state.focused = isFocused
            }
            .onAppear { installMonitor() }
            .onDisappear { removeMonitor() }
    }

    private func installMonitor() {
        guard state.monitor == nil else { return }
        let key = key
        let state = state
        state.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // A local monitor sees every key in the window, so the
            // focus gate is what scopes this to the focused view.
            // Arrow keys carry function/numeric-pad flags; only the
            // shortcut modifiers disqualify a match.
            guard state.focused,
                  event.keyCode == key.keyCode,
                  event.modifierFlags.intersection([.command, .option, .control]).isEmpty
            else { return event }
            state.action()
            return nil
        }
    }

    private func removeMonitor() {
        if let monitor = state.monitor {
            NSEvent.removeMonitor(monitor)
            state.monitor = nil
        }
    }
}

// MARK: - Empty state (macOS 14)

/// `ContentUnavailableView` is macOS 14; Ventura shows the same icon
/// and title as a plain stack.
struct ContentUnavailableView13: View {
    let title: String
    let systemImage: String

    init(_ title: String, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }

    var body: some View {
        if #available(macOS 14, *) {
            ContentUnavailableView {
                Label(title, systemImage: systemImage)
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 28))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - EventKit authorisation (macOS 14 access levels)

extension EKAuthorizationStatus {
    /// `.fullAccess` (macOS 14) is `.authorized` on Ventura and
    /// earlier; they share raw value 3, but compare by case so the
    /// intent stays readable.
    var isFullAccess13: Bool {
        if #available(macOS 14, *) { return self == .fullAccess }
        return self == .authorized
    }

    /// Write-only calendar access does not exist on Ventura: a grant
    /// there is always full access.
    var isWriteOnly13: Bool {
        if #available(macOS 14, *) { return self == .writeOnly }
        return false
    }
}

extension Optional where Wrapped == EKAuthorizationStatus {
    var isFullAccess13: Bool { self?.isFullAccess13 ?? false }
    var isWriteOnly13: Bool { self?.isWriteOnly13 ?? false }
}

// MARK: - ScreenCaptureKit stills (macOS 14 SCScreenshotManager)

/// One door for still captures. macOS 14+ uses `SCScreenshotManager`
/// exactly as upstream; Ventura runs a one-frame `SCStream` with the
/// same filter and configuration, so crop, exclusion, and size
/// semantics match. Returns nil instead of throwing, which is how
/// every call site already treats failure (`try?`).
enum ScreenshotCompat13 {
    static func captureImage(contentFilter filter: SCContentFilter,
                             configuration: SCStreamConfiguration) async -> CGImage? {
        if #available(macOS 14, *) {
            return try? await SCScreenshotManager.captureImage(contentFilter: filter,
                                                               configuration: configuration)
        }
        return await OneShotStreamCapture13.capture(filter: filter, configuration: configuration)
    }
}

/// Ventura one-frame stream capture. Resumes its continuation exactly
/// once: first complete frame, stream error, start failure, or a
/// five-second timeout, whichever comes first.
private final class OneShotStreamCapture13: NSObject, SCStreamOutput, SCStreamDelegate,
                                            @unchecked Sendable {
    private let lock = NSLock()
    private let queue = DispatchQueue(label: "com.vorssaint.screenshot-oneshot")
    private var continuation: CheckedContinuation<CGImage?, Never>?
    private var stream: SCStream?
    private var finished = false

    static func capture(filter: SCContentFilter,
                        configuration: SCStreamConfiguration) async -> CGImage? {
        // Retained across the await by this frame; the stream retains
        // neither its delegate nor (reliably) its outputs.
        let capture = OneShotStreamCapture13()
        return await capture.run(filter: filter, configuration: configuration)
    }

    private func run(filter: SCContentFilter,
                     configuration: SCStreamConfiguration) async -> CGImage? {
        await withCheckedContinuation { continuation in
            lock.lock()
            self.continuation = continuation
            lock.unlock()

            if configuration.pixelFormat == 0 {
                configuration.pixelFormat = kCVPixelFormatType_32BGRA
            }
            let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
            lock.lock()
            self.stream = stream
            lock.unlock()

            do {
                try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
            } catch {
                finish(nil)
                return
            }
            stream.startCapture { [weak self] error in
                if error != nil { self?.finish(nil) }
            }
            queue.asyncAfter(deadline: .now() + 5) { [weak self] in
                self?.finish(nil)
            }
        }
    }

    private func finish(_ image: CGImage?) {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return
        }
        finished = true
        let continuation = self.continuation
        self.continuation = nil
        let stream = self.stream
        self.stream = nil
        lock.unlock()

        stream?.stopCapture { _ in }
        continuation?.resume(returning: image)
    }

    func stream(_ stream: SCStream,
                didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
                of type: SCStreamOutputType) {
        guard type == .screen,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer)
        else { return }
        // Skip idle/blank frames when the status attachment is present;
        // the first frame after start reports `.started` and carries
        // the full image.
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(
                sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
           let rawStatus = attachments.first?[.status] as? Int,
           let status = SCFrameStatus(rawValue: rawStatus),
           status != .complete && status != .started {
            return
        }
        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(pixelBuffer, options: nil, imageOut: &image)
        finish(image)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        finish(nil)
    }
}

// MARK: - ScreenCaptureKit configuration properties (macOS 14)

extension SCStreamConfiguration {
    /// `captureResolution` is macOS 14. On Ventura the explicit
    /// width/height the call site already set decides the result.
    func applyCaptureResolutionBest13() {
        if #available(macOS 14, *) { captureResolution = .best }
    }

    /// `ignoreGlobalClipSingleWindow` is macOS 14. On Ventura a window
    /// partly off screen is clipped to the display, as before Sonoma.
    func applyIgnoreGlobalClipSingleWindow13(_ value: Bool) {
        if #available(macOS 14, *) { ignoreGlobalClipSingleWindow = value }
    }

    /// `preservesAspectRatio` is macOS 14; Ventura keeps the previous
    /// scaling behaviour for resized independent windows.
    func applyPreservesAspectRatio13(_ value: Bool) {
        if #available(macOS 14, *) { preservesAspectRatio = value }
    }

    /// `ignoreShadowsDisplay` / `ignoreShadowsSingleWindow` are
    /// macOS 14; on Ventura window/display shadows may be recorded.
    func applyIgnoreShadows13(display: Bool, singleWindow: Bool) {
        if #available(macOS 14, *) {
            ignoreShadowsDisplay = display
            ignoreShadowsSingleWindow = singleWindow
        }
    }
}

extension SCContentFilter {
    /// `pointPixelScale` is macOS 14. The caller supplies the related
    /// screen's `backingScaleFactor` as the Ventura fallback, which is
    /// equivalent outside mixed-scale display arrangements.
    func pointPixelScale13(fallback: CGFloat) -> CGFloat {
        if #available(macOS 14, *) { return CGFloat(pointPixelScale) }
        return fallback
    }
}

// MARK: - Camera device types (macOS 14)

enum CameraDeviceTypes13 {
    /// `.external` and `.continuityCamera` are macOS 14. On Ventura,
    /// USB cameras and Continuity iPhones both arrive as
    /// `.externalUnknown`, so the preview keeps working there.
    static var current: [AVCaptureDevice.DeviceType] {
        if #available(macOS 14, *) {
            return [.builtInWideAngleCamera, .external, .continuityCamera]
        }
        return [.builtInWideAngleCamera, .externalUnknown]
    }
}


// MARK: - Cooperative activation (macOS 14)

extension NSRunningApplication {
    /// `activate(from:options:)` is macOS 14; Ventura uses the older
    /// `activate(options:)`, which is not cooperative but still brings
    /// the app forward.
    @discardableResult
    func activate13(options: NSApplication.ActivationOptions) -> Bool {
        if #available(macOS 14, *) {
            return activate(from: .current, options: options)
        }
        return activate(options: options)
    }
}

// MARK: - CADisplayLink (macOS 14 on Mac)

/// `CADisplayLink` and the `displayLink(target:selector:)` factories on
/// `NSScreen`/`NSView` are macOS 14 on Mac. On Ventura a run-loop timer
/// at the requested frame rate stands in; timestamps come from
/// `CACurrentMediaTime()`, the same clock display links report, so
/// callers doing phase math see no discontinuity. The timer is not
/// vsync-aligned, which only matters for sub-frame smoothness.
final class DisplayLink13 {
    private(set) var timestamp: CFTimeInterval = 0
    private(set) var targetTimestamp: CFTimeInterval = 0
    private(set) var duration: CFTimeInterval = 0
    var preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)

    private let handler: (DisplayLink13) -> Void
    private let screen: NSScreen?
    private let view: NSView?
    private var nativeLink: AnyObject?
    private var forwarder: AnyObject?
    private var timer: Timer?

    fileprivate init(screen: NSScreen?, view: NSView?,
                     handler: @escaping (DisplayLink13) -> Void) {
        self.screen = screen
        self.view = view
        self.handler = handler
    }

    func add(to runLoop: RunLoop, forMode mode: RunLoop.Mode) {
        if #available(macOS 14, *) {
            let forwarder = DisplayLink13Forwarder(owner: self)
            self.forwarder = forwarder
            let link: CADisplayLink
            if let screen {
                link = screen.displayLink(target: forwarder,
                                          selector: #selector(DisplayLink13Forwarder.fire(_:)))
            } else if let view {
                link = view.displayLink(target: forwarder,
                                        selector: #selector(DisplayLink13Forwarder.fire(_:)))
            } else {
                return
            }
            link.preferredFrameRateRange = preferredFrameRateRange
            link.add(to: runLoop, forMode: mode)
            nativeLink = link
            return
        }
        let rate = Double(preferredFrameRateRange.preferred ?? preferredFrameRateRange.maximum)
        let interval = rate > 0 ? 1.0 / rate : 1.0 / 60.0
        duration = interval
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = CACurrentMediaTime()
            self.timestamp = now
            self.targetTimestamp = now + interval
            self.handler(self)
        }
        runLoop.add(timer, forMode: mode)
        self.timer = timer
    }

    func invalidate() {
        if #available(macOS 14, *) {
            (nativeLink as? CADisplayLink)?.invalidate()
        }
        nativeLink = nil
        forwarder = nil
        timer?.invalidate()
        timer = nil
    }

    deinit { invalidate() }

    fileprivate func fireNative(timestamp: CFTimeInterval,
                                targetTimestamp: CFTimeInterval,
                                duration: CFTimeInterval) {
        self.timestamp = timestamp
        self.targetTimestamp = targetTimestamp
        self.duration = duration
        handler(self)
    }
}

@available(macOS 14, *)
private final class DisplayLink13Forwarder: NSObject {
    weak var owner: DisplayLink13?
    init(owner: DisplayLink13) { self.owner = owner }
    @objc func fire(_ sender: CADisplayLink) {
        owner?.fireNative(timestamp: sender.timestamp,
                          targetTimestamp: sender.targetTimestamp,
                          duration: sender.duration)
    }
}

extension NSScreen {
    func displayLink13(handler: @escaping (DisplayLink13) -> Void) -> DisplayLink13 {
        DisplayLink13(screen: self, view: nil, handler: handler)
    }
}

extension NSView {
    func displayLink13(handler: @escaping (DisplayLink13) -> Void) -> DisplayLink13 {
        DisplayLink13(screen: nil, view: self, handler: handler)
    }
}

// MARK: - File identifier resource values (macOS 13.3)

extension URLResourceKey {
    /// `.fileIdentifierKey` is macOS 13.3; the private key it replaced
    /// still resolves on Ventura and names the same value in bookmark
    /// data, which the shelf's legacy reader already relies on.
    static var fileIdentifierKey13: URLResourceKey {
        if #available(macOS 13.3, *) { return .fileIdentifierKey }
        return URLResourceKey("_NSURLFileIDKey")
    }
}

extension URLResourceValues {
    /// `fileIdentifier` is macOS 13.3; on older Ventura the value is
    /// read through the legacy key instead.
    var fileIdentifier13: UInt64? {
        if #available(macOS 13.3, *) { return fileIdentifier }
        return (allValues[.fileIdentifierKey13] as? NSNumber)?.uint64Value
    }
}
