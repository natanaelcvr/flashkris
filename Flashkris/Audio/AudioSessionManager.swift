import AVFoundation
import Foundation

/// Configures AVAudioSession for hands-free spoken audio over CarPlay / Bluetooth and iPhone speaker.
@MainActor
final class AudioSessionManager {
    func activateForStudy() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .spokenAudio,
            options: [.allowBluetooth, .allowBluetoothA2DP, .defaultToSpeaker, .duckOthers]
        )
        try session.setActive(true, options: .notifyOthersOnDeactivation)
    }

    func deactivate() {
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }
}
