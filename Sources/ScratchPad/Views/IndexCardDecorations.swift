import SwiftUI

// MARK: - 3x5 Index Card Paper Background

struct IndexCardPaperBackground: View {
    var isBack: Bool = false
    var showRuledLines: Bool = true
    var headerHeight: CGFloat = AppConstants.cardHeaderHeight
    var lineSpacing: CGFloat = 24

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: isBack
                            ? [Color(red: 0.985, green: 0.976, blue: 0.945), Color(red: 0.968, green: 0.955, blue: 0.918)]
                            : [Color(red: 0.998, green: 0.992, blue: 0.968), Color(red: 0.988, green: 0.978, blue: 0.944)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            Canvas { context, size in
                // Classic coral-red (front) or slate-blue (back) header rule
                var topRule = Path()
                topRule.move(to: CGPoint(x: 0, y: headerHeight))
                topRule.addLine(to: CGPoint(x: size.width, y: headerHeight))
                context.stroke(
                    topRule,
                    with: .color(isBack
                        ? Color(red: 0.56, green: 0.67, blue: 0.78, opacity: 0.65)
                        : Color(red: 0.87, green: 0.45, blue: 0.44, opacity: 0.60)
                    ),
                    lineWidth: 1.25
                )

                var accentLine = Path()
                accentLine.move(to: CGPoint(x: 0, y: headerHeight + 3))
                accentLine.addLine(to: CGPoint(x: size.width, y: headerHeight + 3))
                context.stroke(
                    accentLine,
                    with: .color(isBack
                        ? Color(red: 0.56, green: 0.67, blue: 0.78, opacity: 0.22)
                        : Color(red: 0.87, green: 0.45, blue: 0.44, opacity: 0.22)
                    ),
                    lineWidth: 0.6
                )

                if showRuledLines {
                    var y = headerHeight + lineSpacing + 4
                    while y < size.height - 52 {
                        var blueLine = Path()
                        blueLine.move(to: CGPoint(x: 0, y: y))
                        blueLine.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(
                            blueLine,
                            with: .color(Color(red: 0.52, green: 0.72, blue: 0.90, opacity: 0.30)),
                            lineWidth: 0.8
                        )
                        y += lineSpacing
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.9),
                            Color(red: 0.78, green: 0.73, blue: 0.64).opacity(0.58)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        }
    }
}

// MARK: - Interactive Peeled Top-Right Corner Flip Control

struct CornerFoldButton: View {
    var isBack: Bool
    var badgeCount: Int = 0
    var action: () -> Void

    @State private var isHovered = false

    private var foldSize: CGFloat { isHovered ? 38 : 30 }

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                CornerUnderlayTriangle()
                    .fill(
                        isBack
                            ? Color(red: 0.87, green: 0.45, blue: 0.44).opacity(0.28)
                            : Color(red: 0.28, green: 0.43, blue: 0.60).opacity(0.25)
                    )
                    .frame(width: foldSize, height: foldSize)

                CornerFlapTriangle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.94, green: 0.91, blue: 0.84),
                                Color(red: 0.99, green: 0.98, blue: 0.94)
                            ],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        )
                    )
                    .frame(width: foldSize, height: foldSize)
                    .shadow(color: Color.black.opacity(isHovered ? 0.24 : 0.14), radius: isHovered ? 5 : 2.5, x: -2, y: 2)

                Image(systemName: isBack ? "square.and.pencil" : "list.bullet.rectangle.portrait")
                    .font(.system(size: isHovered ? 10 : 8.5, weight: .semibold))
                    .foregroundColor(Color(red: 0.28, green: 0.35, blue: 0.45).opacity(isHovered ? 0.95 : 0.68))
                    .offset(x: -5, y: 5)
            }
            .frame(width: 44, height: 44, alignment: .topTrailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.spring(response: 0.22, dampingFraction: 0.72)) {
                isHovered = hovering
            }
        }
        .help(isBack ? "Flip card back to write a note" : "Flip card over to view Notes Database (\(badgeCount))")
    }
}

private struct CornerUnderlayTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct CornerFlapTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + 2, y: rect.maxY - 2))
        path.closeSubpath()
        return path
    }
}

// MARK: - Archival Tag Pill

struct TagPillView: View {
    let tag: String
    var onRemove: (() -> Void)? = nil
    var onTap: (() -> Void)? = nil
    var compact: Bool = false

    var body: some View {
        let swatch = TagPalette.swatch(for: tag)
        HStack(spacing: 4) {
            Text(tag)
                .font(.system(size: compact ? 10.5 : 11.5, weight: .medium))
                .foregroundColor(swatch.text)
                .lineLimit(1)

            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundColor(swatch.text.opacity(0.75))
                }
                .buttonStyle(.plain)
                .help("Remove tag \(tag)")
            }
        }
        .padding(.horizontal, compact ? 7 : 8)
        .padding(.vertical, compact ? 2.5 : 3.5)
        .background(
            Capsule()
                .fill(swatch.background)
        )
        .overlay(
            Capsule()
                .strokeBorder(swatch.border, lineWidth: 0.75)
        )
        .contentShape(Capsule())
        .onTapGesture {
            onTap?()
        }
    }
}
