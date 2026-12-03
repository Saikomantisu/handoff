import AppKit
import ShelfModel
import SwiftUI

/// Starts the drag from AppKit, because only AppKit's drag session reports whether
/// the drop target accepted the Drop. Shots travel as file URLs: terminals get paths,
/// browsers and T3 Code get files.
struct DragSource: NSViewRepresentable {
    let contents: () -> [Shot]
    /// The card's cached thumbnail for a shot, so starting a drag decodes no full-size PNGs.
    let dragImage: (Shot) -> NSImage?
    var onClick: () -> Void = {}
    let onEnd: (_ carried: [Shot], _ accepted: Bool) -> Void

    func makeNSView(context: Context) -> DragSourceView { DragSourceView() }

    func updateNSView(_ view: DragSourceView, context: Context) {
        view.contents = contents
        view.dragImage = dragImage
        view.onClick = onClick
        view.onEnd = onEnd
    }
}

final class DragSourceView: NSView, NSDraggingSource {
    var contents: () -> [Shot] = { [] }
    var dragImage: (Shot) -> NSImage? = { _ in nil }
    var onClick: () -> Void = {}
    var onEnd: ([Shot], Bool) -> Void = { _, _ in }
    private var mouseDown: NSEvent?
    private var carried: [Shot] = []

    // The Shelf belongs to an inactive app; the first click must already work.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) { mouseDown = event }

    override func mouseUp(with event: NSEvent) {
        if mouseDown != nil { onClick() }
        mouseDown = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard let down = mouseDown,
              hypot(event.locationInWindow.x - down.locationInWindow.x,
                    event.locationInWindow.y - down.locationInWindow.y) > 3 else { return }
        mouseDown = nil
        carried = contents()
        let items = carried.enumerated().map { index, shot in
            let item = NSDraggingItem(pasteboardWriter: shot.url as NSURL)
            let offset = CGFloat(index) * 6
            item.setDraggingFrame(bounds.offsetBy(dx: offset, dy: -offset), contents: dragImage(shot) ?? NSImage(contentsOf: shot.url))
            return item
        }
        guard !items.isEmpty else { return }
        beginDraggingSession(with: items, event: down, source: self)
    }

    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy // not .generic: Finder treats that as a move and would take the shot out of Handoff's folder
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onEnd(carried, operation != [])
    }
}
