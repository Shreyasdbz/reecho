// Formats compact timestamps for the transcript history.

import Foundation

/// The time shown beside a transcript, using at most one relative unit.
public enum HistoryTimestamp {
    /// Uses a calendar-day label from yesterday through a week, then an absolute date.
    public static func label(
        for date: Date, relativeTo now: Date, calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        let days =
            calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now))
            .day ?? 0
        if days > 7 {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateStyle = .medium
            return formatter.string(from: date)
        }

        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.unitsStyle = .short
        formatter.dateTimeStyle = .named
        formatter.formattingContext = .beginningOfSentence
        let elapsed = now.timeIntervalSince(date)
        let components: DateComponents
        if days > 0 {
            components = DateComponents(day: -days)
        } else if elapsed >= 3600 {
            components = DateComponents(hour: -Int(elapsed / 3600))
        } else {
            components = DateComponents(minute: elapsed < 60 ? 0 : -Int(elapsed / 60))
        }
        return formatter.localizedString(from: components)
    }
}
