import AppKit
import ShelfModel
import SwiftUI

struct ShelfView: View {
    let shelf: Shelf
    let onResize: (CGSize) -> Void

    var body: some View {
        let shots = shelf.visible.reversed() as [Shot] // newest first
        VStack(alignment: .trailing, spacing: 6) {
            HStack {
                Spacer()
                Button { shelf.dismiss() } label: {
                    Image(systemName: "xmark").font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .help("Hide the Shelf")
                .accessibilityLabel("Hide Shelf")
            }
            if shots.isEmpty {
                Text("No recent shots").foregroundStyle(.secondary).frame(width: 128, height: 80)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(128), spacing: 8), count: min(2, max(1, shots.count))),
                      spacing: 8) {
                ForEach(shots) { shot in
                    ShotView(shot: shot, shelf: shelf)
                }
            }
        }
        .padding(8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { onResize($0) }
    }
}

struct ShotView: View {
    let shot: Shot
    let shelf: Shelf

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
        .accessibilityLabel("Screenshot")
    }
}
