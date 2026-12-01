import Foundation
import ServiceManagement

public final class LaunchAtLoginManager: ObservableObject {
    public static let shared = LaunchAtLoginManager()

    @Published public private(set) var isEnabled: Bool = false

    private init() {
        refresh()
    }

    public func refresh() {
        isEnabled = (SMAppService.mainApp.status == .enabled)
    }

    public func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
            refresh()
            ZoneLogger.shared.info("Launch at login set to \(enabled)")
        } catch {
            ZoneLogger.shared.warn("Failed to update launch at login (\(enabled)): \(error.localizedDescription)")
            refresh()
        }
    }
}
