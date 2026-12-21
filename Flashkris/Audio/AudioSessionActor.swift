import AVFoundation
import Foundation

/// Serializes `AVAudioSession` configuration and activation off the main thread,
/// using iOS 27's asynchronous `activate(options:)` / `deactivate(options:)` APIs when available.
actor AudioSessionActor {
    static let shared = AudioSessionActor()

    /// Declares the audio category without activating the session so iOS populates CarPlay/Bluetooth
    /// routes and `availableInputs` on launch without interrupting active car audio.
    func prepareCategory(
        category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        options: AVAudioSession.CategoryOptions
    ) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(category, mode: mode, options: options)
    }

    func activate(
        category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        options: AVAudioSession.CategoryOptions
    ) async throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(category, mode: mode, options: options)
        if #available(iOS 27.0, *) {
            _ = try await session.activate(options: [])
        } else {
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        }
    }

    func deactivate() async {
        let session = AVAudioSession.sharedInstance()
        if #available(iOS 27.0, *) {
            _ = try? await session.deactivate(options: .notifyOthersOnDeactivation)
        } else {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
