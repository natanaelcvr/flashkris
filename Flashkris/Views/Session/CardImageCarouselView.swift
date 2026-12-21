import SwiftUI
import UIKit

struct CardImageCarouselView: View {
    let images: [Data]
    let maxHeight: CGFloat
    var subject: String = "Question"

    @State private var selectedIndex: Int = 0
    @State private var showFullScreen: Bool = false

    private var uiImages: [UIImage] {
        images.compactMap(UIImage.init(data:))
    }

    var body: some View {
        let decoded = uiImages
        if !decoded.isEmpty {
            TabView(selection: $selectedIndex) {
                ForEach(decoded.enumerated(), id: \.offset) { index, img in
                    ZoomableImageFrame(image: img)
                        .tag(index)
                        .accessibilityElement(children: .ignore)
                        .accessibilityAddTraits(.isImage)
                        .accessibilityLabel(
                            decoded.count > 1
                                ? "\(subject) reference image \(index + 1) of \(decoded.count)"
                                : "\(subject) reference image"
                        )
                }
            }
            .tabViewStyle(.page(indexDisplayMode: decoded.count > 1 ? .automatic : .never))
            .frame(maxWidth: .infinity, minHeight: maxHeight, maxHeight: maxHeight)
            .background(Color(.tertiarySystemFill))
            .clipShape(.rect(cornerRadius: FlashkrisTheme.Radius.medium))
            .overlay(
                RoundedRectangle(cornerRadius: FlashkrisTheme.Radius.medium)
                    .stroke(Color(.separator).opacity(0.4), lineWidth: FlashkrisTheme.Stroke.hairline)
            )
            .overlay(alignment: .topTrailing) {
                HStack(spacing: FlashkrisTheme.Spacing.xs) {
                    if decoded.count > 1 {
                        Text("\(min(selectedIndex + 1, decoded.count)) / \(decoded.count)")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .padding(.horizontal, FlashkrisTheme.Spacing.sm)
                            .padding(.vertical, FlashkrisTheme.Spacing.xs)
                            .background(.ultraThinMaterial, in: Capsule())
                    }

                    Button {
                        showFullScreen = true
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.caption.weight(.semibold))
                            .frame(width: 32, height: 32)
                            .background(.ultraThinMaterial, in: Circle())
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Expand \(subject.lowercased()) image") // [VERIFY]
                }
                .padding(FlashkrisTheme.Spacing.xs)
            }
            .fullScreenCover(isPresented: $showFullScreen) {
                FullScreenImageCarouselSheet(
                    images: decoded,
                    initialIndex: selectedIndex,
                    subject: subject
                )
            }
        }
    }
}
