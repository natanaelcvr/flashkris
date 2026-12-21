import Foundation

@MainActor
protocol AudioSessionManaging: AnyObject {
    var isCarPlayConnected: Bool { get }
    var routeDisplayName: String { get }
    var onInterruptionBegan: (@MainActor () -> Void)? { get set }
    var onInterruptionEnded: (@MainActor (_ shouldResume: Bool) -> Void)? { get set }
    var onRouteDisconnected: (@MainActor () -> Void)? { get set }

    func activateForStudy() async throws
    func deactivate()
    func refreshCurrentRoute()

    #if DEBUG
    var isDebugSimulateCarPlayEnabled: Bool { get }
    func setDebugSimulateCarPlay(_ enabled: Bool)
    #endif
}
