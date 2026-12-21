import AVFoundation
import Foundation

@MainActor
protocol SpeechSynthesizing: AnyObject {
    func speak(_ text: String, rate: Float, voiceIdentifier: String?) async
    func stop()
}
