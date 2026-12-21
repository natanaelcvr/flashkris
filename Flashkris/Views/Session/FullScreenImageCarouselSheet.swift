import SwiftUI

struct FullScreenImageCarouselSheet: View {
    @Environment(\.dismiss) private var dismiss

    let images: [UIImage]
    let subject: String
    @State private var selectedIndex: Int

    init(images: [UIImage], initialIndex: Int, subject: String = "Question") {
        self.images = images
        self.subject = subject
        _selectedIndex = State(initialValue: min(max(0, initialIndex), max(0, images.count - 1)))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                TabView(selection: $selectedIndex) {
                    ForEach(images.enumerated(), id: \.offset) { index, img in
                        ZoomableImageFrame(image: img)
                            .accessibilityIgnoresInvertColors(true)
                            .tag(index)
                            .accessibilityLabel("\(subject) reference image \(index + 1) of \(images.count)")
                            .accessibilityHint("Pinch or double-tap to zoom")
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: images.count > 1 ? .automatic : .never))
                .ignoresSafeArea(edges: .bottom)
            }
            .navigationTitle(images.count > 1 ? "Image \(selectedIndex + 1) of \(images.count)" : "\(subject) Image")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .environment(\.colorScheme, .dark)
    }
}
