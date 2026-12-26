public struct ScrollRuntime: Equatable, Sendable {
    public let hasPermission: Bool
    public let legacyConflict: Bool
    public var tapActive: Bool

    public init(
        accessibilityTrusted: Bool = false,
        postEventAllowed: Bool = false,
        legacyConflict: Bool = false,
        scrollTapEnabled: Bool = false
    ) {
        hasPermission = accessibilityTrusted || postEventAllowed
        self.legacyConflict = legacyConflict
        tapActive = scrollTapEnabled
    }

    public var canInstallTap: Bool { hasPermission && !legacyConflict }

    public enum PermissionAction { case request, settings, none }

    public func permissionAction(alreadyRequested: Bool) -> PermissionAction {
        guard !hasPermission else { return .none }
        return alreadyRequested ? .settings : .request
    }
}
