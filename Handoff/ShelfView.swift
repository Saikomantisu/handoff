import AppKit
import ShelfModel
import SwiftUI

struct ShelfView: View {
    static let cardWidth: CGFloat = 220
    static let maxCardHeight: CGFloat = 180
    static let spacing: CGFloat = 10
    /// How far each card behind the front one peeks out of the collapsed deck.
    static let peek: CGFloat = 10

    let shelf: Shelf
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
        // shortcut: decodes each full PNG on every render; fine for ten shots, cache thumbnails if it stutters.
        let cards = shelf.visible.map { Card(shot: $0, image: NSImage(contentsOf: $0.url)) }
        Group {
            if showsPermissionNotice {
                column { PermissionNotice().floatingCard() }
            } else if cards.isEmpty {
                column { Text("No recent shots").foregroundStyle(.secondary).floatingCard() }
            } else if isExpanded && expandedHeight(cards) > maxStackHeight {
                column { scrollingColumn(cards) }
            } else {
                deck(cards)
            }
        }
        .padding(12) // room for the card shadows inside the borderless panel
        // The toolbar counts too, so reaching for Hide doesn't collapse the deck under the pointer.
        .onHover { isExpanded = $0 }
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
                Button { shelf.clearAll() } label: { Label("Clear All", systemImage: "trash") }
                    .disabled(shelf.shots.isEmpty)
                    .help("Remove every shot")
                Divider().frame(height: 14)
            }
            Button(action: onDismiss) { Label("Hide", systemImage: "xmark").labelStyle(.iconOnly) }
                .help("Hide the Shelf (Esc)")
                .accessibilityLabel("Hide Shelf")
        }
        .buttonStyle(.borderless)
        .font(.callout.weight(.medium))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private func expandedHeight(_ cards: [Card]) -> CGFloat {
        cards.map(\.height).reduce(0, +) + Self.spacing * CGFloat(cards.count - 1)
    }

    /// Fanned out but taller than the screen allows: scroll instead.
    private func scrollingColumn(_ cards: [Card]) -> some View {
        ScrollView {
            VStack(spacing: Self.spacing) {
                ForEach(cards) { ShotCard(card: $0, height: $0.height, showsControls: true, shelf: shelf) }
            }
            .padding(.horizontal, 12)
        }
        .padding(.horizontal, -12) // keep the shadows inside the scroll clip
        .frame(height: maxStackHeight)
        .defaultScrollAnchor(.bottom)
        .scrollIndicators(.never)
    }

    /// Collapsed, the shots sit in a deck with the newest in front; hovered, they fan out into a column.
    /// Only offsets and scales animate. The layout size changes once, so the panel resizes once,
    /// rather than on every frame of the spring (which made the cards judder).
    private func deck(_ cards: [Card]) -> some View {
        let newestFirst = Array(cards.reversed())
        let front = newestFirst[0].height
        let stackHeight = isExpanded ? expandedHeight(cards) : front + Self.peek * CGFloat(min(cards.count - 1, 2))
        let spring: Animation? = reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 1)
        return ZStack(alignment: .bottomTrailing) {
            ForEach(Array(newestFirst.enumerated()), id: \.element.id) { depth, card in
                let layer = CGFloat(min(depth, 2)) // at most two cards peek out behind the front one
                // Fanned out, a card sits above every newer card.
                let above = newestFirst[..<depth].map(\.height).reduce(0, +) + Self.spacing * CGFloat(depth)
                ShotCard(card: card, height: isExpanded ? card.height : front,
                         showsControls: isExpanded || depth == 0, shelf: shelf)
                    .scaleEffect(isExpanded ? 1 : 1 - 0.06 * layer, anchor: .top)
                    .offset(y: isExpanded ? -above : -Self.peek * layer)
                    .opacity(isExpanded || depth <= 2 ? 1 : 0)
                    .zIndex(-Double(depth))
                    .allowsHitTesting(isExpanded || depth == 0)
                    .animation(spring, value: isExpanded)
            }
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

/// A shot with its decoded image, sized to the screenshot's own proportions.
struct Card: Identifiable {
    let shot: Shot
    let image: NSImage?
    var id: URL { shot.url }

    var height: CGFloat {
        guard let size = image?.size, size.width > 0 else { return 120 }
        return min(max(ShelfView.cardWidth * size.height / size.width, 64), ShelfView.maxCardHeight)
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

/// Markup happens in Preview's built-in tools; Handoff notices the save through its folder watcher.
func openInPreview(_ url: URL) {
    guard let preview = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Preview") else { return }
    NSWorkspace.shared.open([url], withApplicationAt: preview, configuration: NSWorkspace.OpenConfiguration())
}

struct ShotCard: View {
    let card: Card
    let height: CGFloat // the card's own height when fanned out, the front card's in the deck
    let showsControls: Bool // cards behind the front of the deck would show stray slivers
    let shelf: Shelf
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
        .frame(width: ShelfView.cardWidth, height: height)
        // Solid backing: dimming and transparent window-capture edges never show the desktop through.
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(shape)
        .overlay {
            // A hint, not a button: the whole card opens Markup, so clicks must reach the drag source.
            if isHovering {
                ZStack {
                    Color.black.opacity(0.3)
                    Label("Mark Up", systemImage: "pencil.tip.crop.circle")
                        .font(.callout.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .glassEffect(in: .capsule)
                }
                .clipShape(shape)
                .allowsHitTesting(false)
            }
        }
        .overlay {
            shape.strokeBorder(isSelected ? Color.accentColor : .white.opacity(0.15), lineWidth: isSelected ? 3 : 1)
                .allowsHitTesting(false)
        }
        .overlay {
            DragSource(contents: { shelf.dragContents(from: url) },
                       onClick: { openInPreview(url) },
                       onEnd: { shelf.dragEnded(carrying: $0, accepted: $1) })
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
            .glassEffect(.regular.tint(tint).interactive(), in: .circle)
            .animation(.spring(response: 0.3, dampingFraction: 1), value: systemImage)
        }
        .buttonStyle(.plain)
        .padding(8)
        .help(label)
        .accessibilityLabel(label)
    }
}
