// Keeps a short local agenda. Event objects, attendees, URLs and notes never enter the recording library.
@preconcurrency import EventKit
import Foundation

struct AgendaEvent: Identifiable, Sendable {
    let id: String
    let title: String
    let start: Date
}

actor MeetingCalendar {
    private let store = EKEventStore()

    func connect() async throws -> Bool {
        try await store.requestFullAccessToEvents()
    }

    func upcoming(now: Date = .now) -> [AgendaEvent] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess,
            let end = Calendar.current.date(byAdding: .day, value: 7, to: now)
        else { return [] }
        let range = store.predicateForEvents(withStart: now, end: end, calendars: nil)
        return store.events(matching: range).filter {
            !$0.isAllDay && $0.status != .canceled && $0.endDate > now
        }.sorted { $0.startDate < $1.startDate }.prefix(40).map { event in
            AgendaEvent(
                id: "\(event.calendarItemIdentifier)-\(event.startDate.timeIntervalSince1970)",
                title: event.title ?? "Untitled meeting", start: event.startDate)
        }
    }
}
