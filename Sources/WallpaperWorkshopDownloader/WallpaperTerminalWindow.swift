import AppKit
import SwiftUI

struct WallpaperTerminalBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .active
    }
}

struct WallpaperTerminalWindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = WindowConfigurationView()
        view.configureWhenAvailable()
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        (view as? WindowConfigurationView)?.configureWhenAvailable()
    }
}

struct WallpaperTerminalKeyHandler: NSViewRepresentable {
    let onSpace: () -> Bool
    let onEscape: () -> Bool
    let onFocusSearch: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.hostView = view
        context.coordinator.installMonitor()
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.hostView = view
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        coordinator.removeMonitor()
    }

    @MainActor
    final class Coordinator {
        var parent: WallpaperTerminalKeyHandler
        weak var hostView: NSView?
        private var monitor: Any?

        init(parent: WallpaperTerminalKeyHandler) {
            self.parent = parent
        }

        func installMonitor() {
            guard monitor == nil else { return }
            let handler: (NSEvent) -> NSEvent? = { @MainActor [weak self] event in
                guard let self,
                      event.window === self.hostView?.window
                else {
                    return event
                }

                let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                if modifiers == .command,
                   event.charactersIgnoringModifiers?.lowercased() == "k"
                {
                    self.parent.onFocusSearch()
                    return nil
                }

                if event.keyCode == 53 {
                    return self.parent.onEscape() ? nil : event
                }

                guard event.keyCode == 49,
                      modifiers.isDisjoint(with: [.command, .control, .option]),
                      !self.isEditingText(in: event.window)
                else {
                    return event
                }

                return self.parent.onSpace() ? nil : event
            }
            monitor = NSEvent.addLocalMonitorForEvents(
                matching: .keyDown,
                handler: handler
            )
        }

        func removeMonitor() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        private func isEditingText(in window: NSWindow?) -> Bool {
            guard let textView = window?.firstResponder as? NSTextView else {
                return false
            }
            return textView.isFieldEditor
        }
    }
}

private final class WindowConfigurationView: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        configureWhenAvailable()
    }

    func configureWhenAvailable() {
        DispatchQueue.main.async { [weak self] in
            guard let window = self?.window else { return }
            window.isOpaque = false
            window.backgroundColor = .clear
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.styleMask.insert(.fullSizeContentView)
            window.isMovableByWindowBackground = false
        }
    }
}
