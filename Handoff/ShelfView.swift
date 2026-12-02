import AppKit
import ShelfModel
import SwiftUI

struct ShelfView: View {
    let shelf: Shelf
    let revision: Int
    let showsPermissionNotice: Bool
    let onDismiss: () -> Void
    let onResize: (CGSize) -> Void

    var body: some View {
        let shots = shelf.visible.reversed() as [Shot] // newest first
        VStack(alignment: .trailing, spacing: 6) {
            HStack {
                if !showsPermissionNotice {
                    Button("Clear all") { shelf.clearAll() }
                        .buttonStyle(.borderless)
                        .font(.caption)
                        .disabled(shelf.shots.isEmpty)
                }
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark").font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .help("Hide the Shelf")
                .accessibilityLabel("Hide Shelf")
            }
            if showsPermissionNotice {
                PermissionNotice()
            } else if shots.isEmpty {
                Text("No recent shots").foregroundStyle(.secondary).frame(width: 128, height: 80)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(128), spacing: 8), count: min(2, shots.count)),
                          spacing: 8) {
                    ForEach(shots) { shot in
                        ShotView(shot: shot, shelf: shelf, revision: revision)
                    }
                }
            }
        }
        .padding(8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { onResize($0) }
    }
}

struct PermissionNotice: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Handoff needs Screen Recording access").font(.headline)
            Text("Turn on Handoff in System Settings → Privacy & Security → Screen & System Audio Recording, then quit and reopen Handoff.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Privacy Settings", action: openScreenRecordingSettings)
        }
        .frame(width: 264, alignment: .leading)
    }
}

/// Markup happens in Preview's built-in tools; Handoff notices the save through its folder watcher.
func openInPreview(_ url: URL) {
    guard let preview = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Preview") else { return }
    NSWorkspace.shared.open([url], withApplicationAt: preview, configuration: NSWorkspace.OpenConfiguration())
}

struct ShotView: View {
    let shot: Shot
    let shelf: Shelf
    let revision: Int // bumps when files change, so the thumbnail reloads
    @State private var isHovering = false

    var body: some View {
        // shortcut: decodes the full PNG on each render; fine for ten shots, cache thumbnails if it stutters.
        Group {
            if let image = NSImage(contentsOf: shot.url) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
            } else {
                Color.secondary.opacity(0.2)
            }
        }
        .frame(width: 128, height: 80)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .opacity(shot.isUsed ? 0.5 : 1) // already dropped, still draggable
        .overlay {
            DragSource(contents: { shelf.dragContents(from: shot.url) },
                       onClick: { openInPreview(shot.url) },
                       onEnd: { shelf.dropEnded(carrying: $0, accepted: $1) })
        }
        .overlay(alignment: .topLeading) {
            let isSelected = shelf.selected.contains(shot.url)
            Button { shelf.toggleSelection(of: shot.url) } label: {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, isSelected ? Color.accentColor : .black.opacity(0.4))
                    .shadow(radius: 1)
            }
            .buttonStyle(.plain)
            .padding(4)
            .accessibilityLabel(isSelected ? "Selected" : "Not selected")
        }
        .overlay(alignment: .topTrailing) {
            if isHovering {
                Button { shelf.remove(shot.url) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.6))
                }
                .buttonStyle(.plain)
                .padding(4)
                .help("Remove this shot")
                .accessibilityLabel("Remove shot")
            }
        }
        .onHover { isHovering = $0 }
        .accessibilityLabel("Screenshot")
    }
}
