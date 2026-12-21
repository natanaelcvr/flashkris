import AVFoundation
import Foundation
import Observation

/// Configures AVAudioSession for hands-free spoken audio over CarPlay / Bluetooth / headphones / iPhone speaker,
/// detects active CarPlay audio routes, and forwards audio interruption and route-disconnect events.
@MainActor
@Observable
final class AudioSessionManager: AudioSessionManaging {
    private(set) var isCarPlayConnected: Bool = false
    private(set) var routeDisplayName: String = "iPhone Speaker"

    @ObservationIgnored var onInterruptionBegan: (@MainActor () -> Void)?
    @ObservationIgnored var onInterruptionEnded: (@MainActor (_ shouldResume: Bool) -> Void)?
    @ObservationIgnored var onRouteDisconnected: (@MainActor () -> Void)?

    @ObservationIgnored private nonisolated(unsafe) var interruptionObserver: NSObjectProtocol?
    @ObservationIgnored private nonisolated(unsafe) var routeChangeObserver: NSObjectProtocol?

    init() {
        refreshCurrentRoute()
        startObserving()
        Task { [weak self] in
            await AudioSessionActor.shared.prepareCategory(
                category: .playAndRecord,
                mode: .spokenAudio,
                options: [.allowBluetoothHFP, .allowBluetoothA2DP, .defaultToSpeaker, .duckOthers]
            )
            self?.refreshCurrentRoute()
        }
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
        refreshCurrentRoute()
    }

    func deactivate() {
        Task { [weak self] in
            await AudioSessionActor.shared.deactivate()
            self?.refreshCurrentRoute()
        }
    }

    #if DEBUG
    static let debugSimulateCarPlayKey = "debug.simulateCarPlay"

    var isDebugSimulateCarPlayEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains("-simulateCarPlay")
            || UserDefaults.standard.bool(forKey: Self.debugSimulateCarPlayKey)
    }

    func setDebugSimulateCarPlay(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: Self.debugSimulateCarPlayKey)
        refreshCurrentRoute()
    }
    #endif

    func refreshCurrentRoute() {
        #if DEBUG
        if isDebugSimulateCarPlayEnabled {
            isCarPlayConnected = true
            routeDisplayName = "CarPlay (Simulated)"
            return
        }
        #endif
        let session = AVAudioSession.sharedInstance()
        let route = session.currentRoute
        let availableInputs = session.availableInputs ?? []
        let hasCarPlayInputAvailable = availableInputs.contains { $0.portType == .carAudio }
        let isExplicitExternalOutput = route.outputs.contains {
            [.bluetoothHFP, .bluetoothA2DP, .bluetoothLE, .headphones].contains($0.portType)
        }

        if Self.isCarPlayRoute(route) || (hasCarPlayInputAvailable && !isExplicitExternalOutput) {
            isCarPlayConnected = true
            routeDisplayName = "CarPlay"
        } else {
            isCarPlayConnected = false
            routeDisplayName = Self.describeRoute(route)
        }
    }

    nonisolated static func isCarPlayRoute(_ route: AVAudioSessionRouteDescription) -> Bool {
        route.outputs.contains { $0.portType == .carAudio }
            || route.inputs.contains { $0.portType == .carAudio }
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

    nonisolated static func describeRoute(_ route: AVAudioSessionRouteDescription) -> String {
        if isCarPlayRoute(route) {
            return "CarPlay"
        }
        if let firstOutput = route.outputs.first {
            switch firstOutput.portType {
            case .bluetoothHFP, .bluetoothA2DP, .bluetoothLE:
                return firstOutput.portName.isEmpty ? "Bluetooth" : firstOutput.portName
            case .headphones:
                return "Headphones"
            case .builtInSpeaker, .builtInReceiver:
                return "iPhone Speaker"
            default:
                return firstOutput.portName.isEmpty ? "Audio Output" : firstOutput.portName
            }
        }
        return "iPhone Speaker"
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
                self.refreshCurrentRoute()
                if lostExternalRoute {
                    self.onRouteDisconnected?()
                }
            }
        }
    }
}
