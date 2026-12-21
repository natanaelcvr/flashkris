import SwiftUI

/// Keeps the display awake during active study sessions and dims screen brightness
/// to minimum after 5 minutes of inactivity, always restoring the user's original brightness.
@MainActor
final class SessionScreenManager {
    private static let dimDelay: Duration = .seconds(5 * 60)
    private static let dimmedBrightness: CGFloat = 0.0

    private var isSessionActive = false
    private var savedBrightness: CGFloat?
    private var dimTask: Task<Void, Never>?

    func beginSession() {
        isSessionActive = true
        UIApplication.shared.isIdleTimerDisabled = true
        scheduleDimIfNeeded()
    }

    func handleScenePhaseChange(_ phase: ScenePhase) {
        guard isSessionActive else { return }
        switch phase {
        case .active:
            UIApplication.shared.isIdleTimerDisabled = true
            scheduleDimIfNeeded()
        case .inactive, .background:
            cancelDimTask()
            restoreBrightnessIfNeeded()
        @unknown default:
            break
        }
    }

    func handleUserInteraction() {
        guard isSessionActive else { return }
        if savedBrightness != nil {
            restoreBrightnessIfNeeded()
        }
        scheduleDimIfNeeded()
    }

    func endSession() {
        isSessionActive = false
        cancelDimTask()
        restoreBrightnessIfNeeded()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func scheduleDimIfNeeded() {
        cancelDimTask()
        guard isSessionActive, savedBrightness == nil else { return }

        dimTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.dimDelay)
            guard !Task.isCancelled, let self, self.isSessionActive else { return }
            self.dimScreen()
        }
    }

    private func dimScreen() {
        guard savedBrightness == nil, let screen = activeScreen else { return }
        savedBrightness = screen.brightness
        screen.brightness = Self.dimmedBrightness
    }

    private func restoreBrightnessIfNeeded() {
        guard let original = savedBrightness else { return }
        savedBrightness = nil
        activeScreen?.brightness = original
    }

    private func cancelDimTask() {
        dimTask?.cancel()
        dimTask = nil
    }

    private var activeScreen: UIScreen? {
        let windowScenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return windowScenes.first(where: { $0.activationState == .foregroundActive })?.screen
            ?? windowScenes.first?.screen
    }
}
