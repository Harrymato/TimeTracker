import Foundation
import CoreGraphics
import Combine

final class ActivityMonitorService: ObservableObject {
    @Published var isInactive = false
    @Published var lastActivityDate = Date()

    private var pollTimer: Timer?
    private var isMonitoring = false

    deinit {
        stop()
    }

    // MARK: - Start/Stop

    func start() {
        guard !isMonitoring else { return }
        isMonitoring = true
        lastActivityDate = Date()
        isInactive = false

        // Poll system idle time every 30 seconds
        pollTimer = Timer.scheduledTimer(
            withTimeInterval: Constants.activityCheckInterval,
            repeats: true
        ) { [weak self] _ in
            self?.checkSystemIdleTime()
        }
    }

    func stop() {
        isMonitoring = false
        pollTimer?.invalidate()
        pollTimer = nil
    }

    // MARK: - System Idle Time (no permissions needed)

    private func checkSystemIdleTime() {
        // CGEventSource reports seconds since last HID event (mouse/keyboard/trackpad)
        // Uses combinedSessionState which covers all input sources system-wide
        let idleSeconds = CGEventSource.secondsSinceLastEventType(
            .combinedSessionState,
            eventType: CGEventType(rawValue: ~0)! // all event types
        )

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            if idleSeconds < Constants.activityCheckInterval {
                // User was active since last check
                self.lastActivityDate = Date()
                if self.isInactive {
                    self.isInactive = false
                }
            } else if idleSeconds >= Constants.inactivityThreshold && !self.isInactive {
                // User has been idle for 15+ minutes
                // Set lastActivityDate to when they actually stopped
                self.lastActivityDate = Date().addingTimeInterval(-idleSeconds)
                self.isInactive = true
            }
        }
    }
}
