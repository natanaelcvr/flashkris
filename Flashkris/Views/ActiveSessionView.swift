import SwiftUI

struct ActiveSessionView: View {
    @Environment(VoiceStudyController.self) private var controller
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Text(controller.phase.rawValue)
                    .font(.headline)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.thinMaterial, in: Capsule())
                Spacer()
                Text("Remaining: \(controller.remainingCount)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if let card = controller.currentCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text(card.categoryPath.joined(separator: " › "))
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text(card.question)
                        .font(.title3)
                        .lineLimit(6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
            }

            if !controller.lastTranscript.isEmpty {
                Text("Heard: \"\(controller.lastTranscript)\"")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if !controller.lastFeedback.isEmpty {
                Text(controller.lastFeedback)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            Spacer()

            HStack(spacing: 16) {
                Button(role: .destructive) {
                    onClose()
                } label: {
                    Label("Stop & Save", systemImage: "stop.fill")
                        .font(.title3.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
    }
}
