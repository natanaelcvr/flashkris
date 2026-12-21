import Foundation

@MainActor
protocol AudioSessionManaging: AnyObject {
    var onInterruptionBegan: (@MainActor () -> Void)? { get set }
    var onInterruptionEnded: (@MainActor (_ shouldResume: Bool) -> Void)? { get set }
    var onRouteDisconnected: (@MainActor () -> Void)? { get set }

    func activateForStudy() async throws
    func deactivate()
}
