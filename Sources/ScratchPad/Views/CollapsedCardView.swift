import AppKit
import SwiftUI

/// Clean miniature stacked 3x5 index card icon that lives persistently on the desktop.
/// Click-to-expand and drag-to-move are handled natively at the NSWindow level (CardWindow)
/// so dragging never drops events even when coming from another app.
struct CollapsedCardView: View {
    @ObservedObject var store: ScratchPadStore
    var onExpand: () -> Void
    var onFlipOpen: () -> Void
    var onOpenSettings: () -> Void

    @State private var isHovered = false

    var body: some View {
        ZStack {
            // Subtle stacked second index card peeking underneath for physical depth
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(red: 0.94, green: 0.92, blue: 0.86))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color(red: 0.75, green: 0.70, blue: 0.61).opacity(0.6), lineWidth: 0.8)
                )
                .frame(width: 78, height: 50)
                .rotationEffect(.degrees(isHovered ? -4.5 : -2.5))
                .offset(x: -2, y: 2)

            // Front miniature 3x5 notecard (clean — no blue corner pen mark)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.998, green: 0.992, blue: 0.968),
                                Color(red: 0.985, green: 0.973, blue: 0.935)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                Canvas { context, size in
                    var red = Path()
                    red.move(to: CGPoint(x: 0, y: 15))
                    red.addLine(to: CGPoint(x: size.width, y: 15))
                    context.stroke(red, with: .color(Color(red: 0.87, green: 0.45, blue: 0.44, opacity: 0.65)), lineWidth: 1)

                    for y in stride(from: 24.0, through: 44.0, by: 8.0) {
                        var line = Path()
                        line.move(to: CGPoint(x: 6, y: y))
                        line.addLine(to: CGPoint(x: size.width - 6, y: y))
                        context.stroke(line, with: .color(Color(red: 0.52, green: 0.72, blue: 0.90, opacity: 0.38)), lineWidth: 0.7)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                // Clean header label
                Text("NOTES")
                    .font(.system(size: 6.5, weight: .bold, design: .monospaced))
                    .tracking(0.6)
                    .foregroundColor(Color(red: 0.36, green: 0.33, blue: 0.29))
                    .padding(.leading, 7)
                    .padding(.top, 4)

                // Optional queued/pinned status micro-badges on bottom edge
                VStack {
                    Spacer()
                    HStack {
                        if !store.pendingQueue.isEmpty {
                            HStack(spacing: 2) {
                                Circle()
                                    .fill(Color.orange)
                                    .frame(width: 5, height: 5)
                                Text("\(store.pendingQueue.count)")
                                    .font(.system(size: 8, weight: .bold, design: .rounded))
                                    .foregroundColor(Color.orange.opacity(0.9))
                            }
                            .padding(.leading, 6)
                            .padding(.bottom, 4)
                        }
                        Spacer()
                        if store.pinMode == .floating {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 7.5))
                                .foregroundColor(Color(red: 0.80, green: 0.36, blue: 0.34).opacity(0.8))
                                .padding(.trailing, 6)
                                .padding(.bottom, 4)
                        }
                    }
                }
            }
            .frame(width: 78, height: 50)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color(red: 0.74, green: 0.68, blue: 0.59).opacity(0.75), lineWidth: 0.9)
            )
            .shadow(color: Color.black.opacity(isHovered ? 0.28 : 0.20), radius: isHovered ? 8 : 5, x: 0, y: isHovered ? 4 : 2.5)
            .scaleEffect(isHovered ? 1.04 : 1.0)
        }
        .frame(width: AppConstants.collapsedSize.width, height: AppConstants.collapsedSize.height)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.spring(response: 0.22, dampingFraction: 0.75)) {
                isHovered = hovering
            }
        }
        .contextMenu {
            Button("New Note") { onExpand() }
            Button("View Notes Database") { onFlipOpen() }
            Divider()
            Button(store.pinMode == .desktop ? "Float on Top of Windows" : "Pin to Desktop") {
                store.togglePinMode()
            }
            Button("Settings…") { onOpenSettings() }
            Divider()
            Button("Hide Desktop Card") { store.showDesktopIcon = false }
            Button("Quit ScratchPad") { NSApp.terminate(nil) }
        }
        .help("Click to open ScratchPad • Drag anywhere to move • Right-click for options")
    }
}
