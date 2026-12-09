import SwiftUI

/// Root view hosted inside CardWindow.
/// Morphs between the compact miniature desktop card and the expanded 3D-flippable 3x5 index card.
struct IndexCardContainerView: View {
    @ObservedObject var store: ScratchPadStore
    @StateObject private var speech = SpeechManager()

    // Draft state persists across flips and collapse/expand so half-written notes are never lost
    @State private var draftNoteText: String = ""
    @State private var draftSelectedTags: [String] = []
    @State private var draftAttachments: [DraftAttachment] = []

    var onOpenSettings: () -> Void

    var body: some View {
        Group {
            if store.isExpanded {
                FlipCardHost(
                    isFlipped: store.isFlipped,
                    front: {
                        FrontCardView(
                            store: store,
                            speech: speech,
                            noteText: $draftNoteText,
                            selectedTags: $draftSelectedTags,
                            attachments: $draftAttachments,
                            isFocused: store.isExpanded && !store.isFlipped,
                            onFlipToBack: {
                                if speech.isListening { speech.stop() }
                                withAnimation(.spring(response: 0.50, dampingFraction: 0.84)) {
                                    store.isFlipped = true
                                }
                                if store.isConfigured {
                                    Task { await store.syncAll() }
                                }
                            },
                            onCollapse: {
                                if speech.isListening { speech.stop() }
                                store.setExpanded(false)
                            },
                            onOpenSettings: onOpenSettings
                        )
                    },
                    back: {
                        BackCardView(
                            store: store,
                            onFlipToFront: {
                                withAnimation(.spring(response: 0.50, dampingFraction: 0.84)) {
                                    store.isFlipped = false
                                }
                            },
                            onCollapse: {
                                store.setExpanded(false)
                            },
                            onOpenSettings: onOpenSettings
                        )
                    }
                )
                .frame(
                    width: AppConstants.expandedSize.width - 20,
                    height: AppConstants.expandedSize.height - 20
                )
                .shadow(color: Color.black.opacity(0.24), radius: 12, x: 0, y: 6)
                .padding(10)
            } else {
                CollapsedCardView(
                    store: store,
                    onExpand: {
                        store.setExpanded(true, flipToBack: false)
                    },
                    onFlipOpen: {
                        store.setExpanded(true, flipToBack: true)
                    },
                    onOpenSettings: onOpenSettings
                )
            }
        }
        .background(Color.clear)
    }
}

// MARK: - Smooth 3D Card Flip with Strict 90-Degree Midpoint Crossfade (Zero Bleed-Through)

private struct FlipCardHost<Front: View, Back: View>: View {
    var isFlipped: Bool
    @ViewBuilder var front: () -> Front
    @ViewBuilder var back: () -> Back

    var body: some View {
        ZStack {
            front()
                .modifier(FlipVisibilityModifier(angle: isFlipped ? 180 : 0, isBackFace: false))
                .rotation3DEffect(
                    .degrees(isFlipped ? 180 : 0),
                    axis: (x: 0, y: 1, z: 0),
                    perspective: 0.42
                )
                .allowsHitTesting(!isFlipped)

            back()
                .modifier(FlipVisibilityModifier(angle: isFlipped ? 180 : 0, isBackFace: true))
                .rotation3DEffect(
                    .degrees(isFlipped ? 0 : -180),
                    axis: (x: 0, y: 1, z: 0),
                    perspective: 0.42
                )
                .allowsHitTesting(isFlipped)
        }
    }
}

private struct FlipVisibilityModifier: AnimatableModifier {
    var angle: Double
    let isBackFace: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        let visible = isBackFace ? (angle >= 90) : (angle < 90)
        content.opacity(visible ? 1 : 0)
    }
}
