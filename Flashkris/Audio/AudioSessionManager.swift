import AVFoundation
import Foundation

/// Configures AVAudioSession for hands-free spoken audio over Bluetooth / headphones / iPhone speaker
/// and forwards audio interruption and route-disconnect events.
@MainActor
final class AudioSessionManager: AudioSessionManaging {
    var onInterruptionBegan: (@MainActor () -> Void)?
    var onInterruptionEnded: (@MainActor (_ shouldResume: Bool) -> Void)?
    var onRouteDisconnected: (@MainActor () -> Void)?

    private nonisolated(unsafe) var interruptionObserver: NSObjectProtocol?
    private nonisolated(unsafe) var routeChangeObserver: NSObjectProtocol?

    init() {
        startObserving()
    }

    deinit {
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
        if let routeChangeObserver {
            NotificationCenter.default.removeObserver(routeChangeObserver)
        }
    }

    func activateForStudy() async throws {
        try await AudioSessionActor.shared.activate(
            category: .playAndRecord,
            mode: .spokenAudio,
            options: [.allowBluetoothHFP, .allowBluetoothA2DP, .defaultToSpeaker, .duckOthers]
        )
    }

    func deactivate() {
        Task {
            await AudioSessionActor.shared.deactivate()
        }
    }

    nonisolated static func isExternalCarOrBluetoothRoute(_ route: AVAudioSessionRouteDescription) -> Bool {
        let externalPorts: Set<AVAudioSession.Port> = [
            .carAudio,
            .bluetoothHFP,
            .bluetoothA2DP,
            .bluetoothLE,
        ]
        return route.outputs.contains { externalPorts.contains($0.portType) }
            || route.inputs.contains { externalPorts.contains($0.portType) }
    }

    private func startObserving() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()

        interruptionObserver = center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: session,
            queue: .main
        ) { [weak self] notification in
            guard
                let userInfo = notification.userInfo,
                let typeRaw = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
                let type = AVAudioSession.InterruptionType(rawValue: typeRaw)
            else {
                return
            }

            let optionsRaw = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let shouldResume = AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume)

            MainActor.assumeIsolated {
                guard let self else { return }
                switch type {
                case .began:
                    self.onInterruptionBegan?()
                case .ended:
                    self.onInterruptionEnded?(shouldResume)
                @unknown default:
                    break
                }
            }
        }

        routeChangeObserver = center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: session,
            queue: .main
        ) { [weak self] notification in
            let reasonRaw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0
            let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw)
            let previousRoute = notification.userInfo?[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription
            let lostExternalRoute = reason == .oldDeviceUnavailable
                && previousRoute.map(Self.isExternalCarOrBluetoothRoute) == true

            MainActor.assumeIsolated {
                guard let self else { return }
                if lostExternalRoute {
                    self.onRouteDisconnected?()
                }
            }
        }
    }
}
