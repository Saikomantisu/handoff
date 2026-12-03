import AppKit
import ImageIO
import ShelfModel
import SwiftUI

struct ShelfView: View {
    static let cardWidth: CGFloat = 220
    /// Every preview is the same height, about a 16:10 window; other shapes are cropped to fill.
    static let cardHeight: CGFloat = 140
    static let spacing: CGFloat = 10
    /// How far each card behind the front one peeks out of the collapsed deck.
    static let peek: CGFloat = 10
    /// The top of the deck, just under the toolbar, doesn't open it, so a pointer that slips off Clear All or Hide leaves it shut.
    static let hoverDeadZone: CGFloat = 30

    let shelf: Shelf
    let thumbnails: Thumbnails
    let revision: Int // bumps when files change, so thumbnails reload
    let showsPermissionNotice: Bool
    let maxStackHeight: CGFloat
    let onDismiss: () -> Void
    let onResize: (CGSize) -> Void
    @State private var isExpanded = false
    @State private var toolbarHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Oldest first, so the newest card sits at the bottom, nearest the corner it appeared in.
        let cards = thumbnails.cards(for: shelf.visible)
        Group {
            if showsPermissionNotice {
                column { PermissionNotice().floatingCard() }
            } else if cards.isEmpty {
                column { Text("No recent shots").foregroundStyle(.secondary).floatingCard() }
            } else {
                deck(cards)
            }
        }
        .padding(12) // room for the card shadows inside the borderless panel
        // Only the cards open the deck, so reaching for Clear All or Hide leaves it shut;
        // once open, the toolbar counts too, so the deck doesn't collapse under the pointer.
        .onContinuousHover { phase in
            switch phase {
            case .active(let point):
                if !isExpanded, point.y > 12 + toolbarHeight + Self.spacing + Self.hoverDeadZone { isExpanded = true }
            case .ended:
                isExpanded = false
            }
        }
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { onResize($0) }
        // Pinned to the bottom of the panel, so the front card never moves while the deck opens or closes.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    }

    private func column(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .trailing, spacing: Self.spacing) {
            toolbar
            content()
        }
    }

    private var toolbar: some View {
        HStack(spacing: 4) {
            if !showsPermissionNotice {
                Button { shelf.clearAll() } label: { Label("Clear All", systemImage: "trash").toolbarItem() }
                    .disabled(shelf.visible.isEmpty)
                    .help("Remove the shots shown")
                Divider().frame(height: 14)
            }
            Button(action: onDismiss) { Label("Hide", systemImage: "xmark").labelStyle(.iconOnly).toolbarItem() }
                .help("Hide the Shelf (Esc)")
                .accessibilityLabel("Hide Shelf")
        }
        .buttonStyle(HoverButtonStyle())
        .font(.callout.weight(.medium))
        .padding(.horizontal, 4) // the rest is each button's own hover area
        .padding(.vertical, 2)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private func expandedHeight(_ cards: [Card]) -> CGFloat {
        Self.cardHeight * CGFloat(cards.count) + Self.spacing * CGFloat(cards.count - 1)
    }

    /// Collapsed, the shots sit in a deck with the newest in front; hovered, they fan out into a column,
    /// which scrolls when it is taller than the screen allows.
    /// Only offsets and scales animate. The layout size changes once, so the panel resizes once,
    /// rather than on every frame of the spring (which made the cards judder).
    private func deck(_ cards: [Card]) -> some View {
        let newestFirst = Array(cards.reversed())
        let fullHeight = isExpanded ? expandedHeight(cards) : Self.cardHeight + Self.peek * CGFloat(min(cards.count - 1, 2))
        let stackHeight = min(fullHeight, maxStackHeight)
        // Shadow room inside the scroll clip; no wider than the gap, so cards never slide under the toolbar.
        let bleed = Self.spacing
        let spring: Animation? = reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 1)
        return ZStack(alignment: .bottomTrailing) {
            ScrollView {
                ZStack(alignment: .bottomTrailing) {
                    ForEach(Array(newestFirst.enumerated()), id: \.element.id) { depth, card in
                        let layer = CGFloat(min(depth, 2)) // at most two cards peek out behind the front one
                        // Fanned out, a card sits above every newer card.
                        let above = (Self.cardHeight + Self.spacing) * CGFloat(depth)
                        ShotCard(card: card, showsControls: isExpanded || depth == 0, shelf: shelf, thumbnails: thumbnails)
                            .scaleEffect(isExpanded ? 1 : 1 - 0.06 * layer, anchor: .top)
                            .offset(y: isExpanded ? -above : -Self.peek * layer)
                            .opacity(isExpanded || depth <= 2 ? 1 : 0)
                            .zIndex(-Double(depth))
                            .allowsHitTesting(isExpanded || depth == 0)
                            .animation(spring, value: isExpanded)
                    }
                }
                .frame(width: Self.cardWidth, height: fullHeight, alignment: .bottomTrailing)
                // Invisible, but not fully transparent: the window server sends scrolls over
                // clear pixels to the app behind, so the gaps between cards would drop them.
                .background(Color.black.opacity(0.01))
                .padding(bleed)
            }
            .frame(height: stackHeight + 2 * bleed)
            .padding(-bleed)
            .defaultScrollAnchor(.bottom) // the newest card stays in the corner as the column grows
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.never)
            // Clip only a column that scrolls, so collapsing cards stay visible as they slide home.
            .scrollClipDisabled(fullHeight <= maxStackHeight)
            Text("\(cards.count)")
                .font(.callout.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white)
                .contentTransition(.numericText(value: Double(cards.count)))
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .glassEffect(.regular.tint(.accentColor), in: .capsule)
                .offset(x: 6, y: -(stackHeight - 14))
                .opacity(!isExpanded && cards.count > 1 ? 1 : 0)
                .allowsHitTesting(false)
                .animation(spring, value: isExpanded)
                .animation(spring, value: cards.count)
                .accessibilityLabel("\(cards.count) shots")
            toolbar
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { toolbarHeight = $0 }
                .offset(y: -(stackHeight + Self.spacing))
                .animation(spring, value: isExpanded)
        }
        .frame(width: Self.cardWidth, height: stackHeight + Self.spacing + toolbarHeight, alignment: .bottomTrailing)
    }
}

/// A shot with its decoded image.
struct Card: Identifiable {
    let shot: Shot
    let image: NSImage?
    var id: URL { shot.url }
}

/// Card-sized previews, decoded once per version of each file. The Shelf redraws on every hover change,
/// and decoding ten full-size screenshots each time blocked the main thread for a second, freezing the deck mid-animation.
final class Thumbnails {
    private var cache: [URL: (modified: Date?, image: NSImage?)] = [:]

    func cards(for shots: [Shot]) -> [Card] {
        var kept: [URL: (modified: Date?, image: NSImage?)] = [:] // drops shots that left the Shelf
        let cards = shots.map { shot in
            let modified = try? shot.url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            let entry = cache[shot.url].flatMap { $0.modified == modified ? $0 : nil }
                ?? (modified: modified, image: Self.thumbnail(of: shot.url)) // new, or saved again by Markup
            kept[shot.url] = entry
            return Card(shot: shot, image: entry.image)
        }
        cache = kept
        return cards
    }

    /// The preview a card already shows, without decoding anything.
    func image(for url: URL) -> NSImage? { cache[url]?.image }

    /// Just big enough to fill a card on a 2x screen.
    private static func thumbnail(of url: URL) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
              let height = properties[kCGImagePropertyPixelHeight] as? CGFloat else { return nil }
        // The card crops to fill, so the tighter side sets the scale; ImageIO bounds the longer side.
        let scale = min(1, max(ShelfView.cardWidth * 2 / width, ShelfView.cardHeight * 2 / height))
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceShouldCacheImmediately: true, // decode now, not on the first draw
                       kCGImageSourceThumbnailMaxPixelSize: max(width, height) * scale] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return NSImage(cgImage: image, size: .zero)
    }
}

extension View {
    /// The free-floating glass card used for the notice and the empty state.
    func floatingCard() -> some View {
        padding(14)
            .frame(width: ShelfView.cardWidth, alignment: .leading)
            .glassEffect(in: .rect(cornerRadius: 12))
    }
}

struct PermissionNotice: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Handoff needs Screen Recording access").font(.headline)
            Text("Turn on Handoff in System Settings → Privacy & Security → Screen & System Audio Recording, then quit and reopen Handoff.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Open Privacy Settings", action: openScreenRecordingSettings)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Copies a shot out of the temporary folder to wherever the user picks.
func saveCopy(of shot: Shot) {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = shot.url.lastPathComponent
    panel.allowedContentTypes = [.png]
    panel.level = NSWindow.Level(NSWindow.Level.statusBar.rawValue + 1) // above the Shelf
    NSApp.activate() // the Shelf never activates Handoff, and an inactive app's panel opens behind others
    guard panel.runModal() == .OK, let destination = panel.url else { return }
    do {
        // Atomic: replacing a file the panel already confirmed never leaves it half-written.
        try Data(contentsOf: shot.url).write(to: destination, options: .atomic)
    } catch {
        NSAlert(error: error).runModal()
    }
}

extension View {
    /// The capsule behind the hover actions on a card.
    func pill() -> some View {
        font(.callout.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .glassEffect(.regular.interactive(), in: .capsule)
    }
}

/// Markup happens in Preview's built-in tools; Handoff notices the save through its folder watcher.
func openInPreview(_ url: URL) {
    guard let preview = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Preview") else { return }
    NSWorkspace.shared.open([url], withApplicationAt: preview, configuration: NSWorkspace.OpenConfiguration())
}

struct ShotCard: View {
    let card: Card
    let showsControls: Bool // cards behind the front of the deck would show stray slivers
    let shelf: Shelf
    let thumbnails: Thumbnails
    @State private var isHovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let url = card.shot.url
        let isSelected = shelf.selected.contains(url)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Group {
            if let image = card.image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Color.secondary.opacity(0.2)
            }
        }
        .opacity(card.shot.isUsed ? 0.45 : 1) // already dropped, still draggable
        .frame(width: ShelfView.cardWidth, height: ShelfView.cardHeight)
        // Solid backing: dimming and transparent window-capture edges never show the desktop through.
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(shape)
        .overlay {
            if isHovering { Color.black.opacity(0.3).clipShape(shape).allowsHitTesting(false) }
        }
        .overlay {
            shape.strokeBorder(isSelected ? Color.accentColor : .white.opacity(0.15), lineWidth: isSelected ? 3 : 1)
                .allowsHitTesting(false)
        }
        .overlay {
            DragSource(contents: { shelf.dragContents(from: url) },
                       dragImage: { thumbnails.image(for: $0.url) },
                       onClick: { openInPreview(url) },
                       onEnd: { shelf.dragEnded(carrying: $0, accepted: $1) })
        }
        .overlay {
            if isHovering {
                // The rest of the card still opens Markup on click and drags on drag, through the drag source.
                HStack(spacing: 6) {
                    Button { openInPreview(url) } label: {
                        Label("Mark Up", systemImage: "pencil.tip.crop.circle").pill()
                    }
                    .help("Mark up in Preview")
                    Button { saveCopy(of: card.shot) } label: {
                        Label("Save", systemImage: "square.and.arrow.down").pill()
                    }
                    .help("Save a copy")
                }
                .buttonStyle(HoverButtonStyle())
            }
        }
        .overlay(alignment: .topLeading) {
            if showsControls {
                // An empty glass disc reads as unchecked, like Photos' select mode.
                CornerButton(systemImage: isSelected ? "checkmark" : nil, tint: isSelected ? .accentColor : nil,
                             label: isSelected ? "Selected" : "Not selected") { shelf.toggleSelection(of: url) }
            }
        }
        .overlay(alignment: .topTrailing) {
            if isHovering {
                CornerButton(systemImage: "xmark", tint: nil, label: "Remove shot") { shelf.remove(url) }
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .shadow(color: .black.opacity(0.28), radius: 10, y: 4)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        // Insertions only: a removal snaps, because the panel resizes at once and would clip a fade.
        .transition(.asymmetric(
            insertion: reduceMotion
                ? AnyTransition.opacity.animation(.easeOut(duration: 0.2))
                : AnyTransition.opacity.combined(with: .scale(scale: 0.9, anchor: .bottomTrailing))
                    .animation(.spring(response: 0.35, dampingFraction: 1)),
            removal: .identity))
        .accessibilityLabel(card.shot.isUsed ? "Dropped screenshot" : "Screenshot")
        // The hover buttons never appear for VoiceOver, so the card offers the same actions.
        .accessibilityAction(named: "Mark Up") { openInPreview(url) }
        .accessibilityAction(named: "Save a copy") { saveCopy(of: card.shot) }
        .accessibilityAction(named: "Remove shot") { shelf.remove(url) }
    }
}

/// A round glass control pinned to a card corner, legible over any screenshot.
struct CornerButton: View {
    let systemImage: String?
    let tint: Color?
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(tint == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(.white))
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
            }
            .frame(width: 24, height: 24)
            .contentShape(.circle) // an empty (unselected) disc draws nothing hit-testable otherwise
            .glassEffect(.regular.tint(tint).interactive(), in: .circle)
            .animation(.spring(response: 0.3, dampingFraction: 1), value: systemImage)
        }
        .buttonStyle(HoverButtonStyle())
        .padding(8)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// A wash over the control under the pointer, deeper while pressed, so every Shelf button reads as clickable.
/// Capsule-shaped, which also fills a round corner button exactly.
struct HoverButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Highlight(configuration: configuration) }

    private struct Highlight: View {
        let configuration: Configuration
        @State private var isHovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let wash = !isEnabled ? 0 : configuration.isPressed ? 0.22 : isHovering ? 0.12 : 0
            configuration.label
                .overlay { Capsule().fill(.primary.opacity(wash)).allowsHitTesting(false) }
                .opacity(isEnabled ? 1 : 0.4)
                .onHover { isHovering = $0 }
                .animation(.easeOut(duration: 0.12), value: wash)
        }
    }
}

extension View {
    /// Room around a toolbar label for its hover wash.
    func toolbarItem() -> some View {
        padding(.horizontal, 8).padding(.vertical, 4).contentShape(.capsule)
    }
}
