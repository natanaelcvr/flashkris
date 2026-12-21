import SwiftUI

struct CardImageCarouselView: View {
    let imageSources: [String]
    let maxHeight: CGFloat
    var subject: String = "Question"

    @State private var selectedIndex: Int = 0
    @State private var showFullScreen: Bool = false
    @State private var decodedImages: [UIImage] = []

    var body: some View {
        VStack(spacing: 0) {
            if !decodedImages.isEmpty {
                TabView(selection: $selectedIndex) {
                    ForEach(decodedImages.enumerated(), id: \.offset) { index, img in
                        ZoomableImageFrame(image: img)
                            .accessibilityIgnoresInvertColors(true)
                            .tag(index)
                            .accessibilityElement(children: .ignore)
                            .accessibilityAddTraits(.isImage)
                            .accessibilityLabel(
                                decodedImages.count > 1
                                    ? "\(subject) reference image \(index + 1) of \(decodedImages.count)"
                                    : "\(subject) reference image"
                            )
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: decodedImages.count > 1 ? .automatic : .never))
                .frame(maxWidth: .infinity, minHeight: maxHeight, maxHeight: maxHeight)
                .background(Color(.tertiarySystemFill))
                .clipShape(.rect(cornerRadius: FlashkrisTheme.Radius.medium))
                .overlay(
                    RoundedRectangle(cornerRadius: FlashkrisTheme.Radius.medium)
                        .stroke(Color(.separator).opacity(0.4), lineWidth: FlashkrisTheme.Stroke.hairline)
                )
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: FlashkrisTheme.Spacing.xs) {
                        if decodedImages.count > 1 {
                            Text("\(min(selectedIndex + 1, decodedImages.count)) / \(decodedImages.count)")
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
                        images: decodedImages,
                        initialIndex: selectedIndex,
                        subject: subject
                    )
                }
            }
        }
        .task(id: imageSources) {
            selectedIndex = 0
            let sources = imageSources
            decodedImages = await Task.detached(priority: .userInitiated) {
                Self.decodeImages(from: sources)
            }.value
        }
    }

    nonisolated private static func decodeImages(from sources: [String]) -> [UIImage] {
        sources.compactMap { raw in
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            let base64Part: String
            if let commaIndex = trimmed.firstIndex(of: ","),
               trimmed[..<commaIndex].lowercased().contains("base64") {
                base64Part = String(trimmed[trimmed.index(after: commaIndex)...])
            } else {
                base64Part = trimmed
            }
            guard let data = Data(base64Encoded: base64Part, options: .ignoreUnknownCharacters) else {
                return nil
            }
            return UIImage(data: data)
        }
    }
}
