import AppKit
import Observation
import ShelfModel
import SwiftUI

/// The Shelf window: a non-activating floating panel that never takes focus when it appears,
/// joins every Space and shows over full-screen apps. It follows `shelf.isShown`.
final class ShelfPanel: NSPanel {
    private let shelf: Shelf
    private var home: NSScreen?
    private var size = CGSize.zero
    private var revision = 0
    private let thumbnails = Thumbnails()
    private var pendingShrink: Task<Void, Never>?

    /// Shows the Screen Recording explanation in place of shots, independent of the model.
    var showsPermissionNotice = false {
        didSet {
            guard showsPermissionNotice != oldValue else { return }
            refresh()
            sync()
        }
    }

    init(shelf: Shelf) {
        self.shelf = shelf
        super.init(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless],
                   backing: .buffered, defer: true)
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false // the cards draw their own shadows
        let host = NSHostingView(rootView: makeView())
        host.sizingOptions = [] // the panel sizes itself from the reported content size
        contentView = host
        follow()
    }

    /// Shot files changed on disk (for example, Markup saved in Preview): redraw the thumbnails.
    func refresh() {
        revision += 1
        (contentView as? NSHostingView<ShelfView>)?.rootView = makeView()
    }

    private func makeView() -> ShelfView {
        // The stack scrolls rather than run off a short screen; 96 covers the toolbar, padding and margins.
        let maxStackHeight = ((home ?? NSScreen.main)?.visibleFrame.height ?? 800) - 96
        return ShelfView(shelf: shelf, thumbnails: thumbnails, revision: revision, showsPermissionNotice: showsPermissionNotice,
                         maxStackHeight: maxStackHeight, onDismiss: { [weak self] in self?.dismiss() }) { [weak self] size in
            self?.resize(to: size)
        }
    }

    override var canBecomeKey: Bool { true }

    // Esc while the Shelf is focused.
    override func cancelOperation(_ sender: Any?) { dismiss() }

    private func dismiss() {
        if showsPermissionNotice { showsPermissionNotice = false } else { shelf.dismiss() }
    }

    /// The Shelf appears on the screen holding `point` (the pointer when the capture ended).
    func place(on point: NSPoint) {
        home = NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? NSScreen.main
        refresh() // the new screen may be shorter
        if isVisible { anchor() } // already shown: isShown won't change, so move it here
    }

    private func follow() {
        withObservationTracking { _ = shelf.isShown } onChange: { [weak self] in
            Task { @MainActor in
                self?.sync()
                self?.follow()
            }
        }
    }

    private var wantsShown: Bool { shelf.isShown || showsPermissionNotice }

    /// Fades in and out. A fade-out caught by a new show reverses from the current alpha.
    private func sync() {
        let show = wantsShown
        if show {
            anchor()
            if !isVisible { alphaValue = 0 }
            orderFrontRegardless()
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = show ? 0.2 : 0.15
            animator().alphaValue = show ? 1 : 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.wantsShown else { return }
                self.orderOut(nil)
            }
        }
    }

    /// Grows at once, so opening cards have room; shrinks after the collapse animation has played.
    private func resize(to newSize: CGSize) {
        pendingShrink?.cancel()
        guard newSize.height < size.height || newSize.width < size.width else {
            size = newSize
            return anchor()
        }
        pendingShrink = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.size = newSize
            self?.anchor()
        }
    }

    /// Bottom-right corner of the home screen.
    private func anchor() {
        guard let area = (home ?? NSScreen.main)?.visibleFrame, size != .zero else { return }
        setFrame(NSRect(x: area.maxX - size.width - 16, y: area.minY + 16,
                        width: size.width, height: size.height), display: true)
    }
}
