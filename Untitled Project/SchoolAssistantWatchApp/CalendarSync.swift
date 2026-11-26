import CryptoKit
import EventKit
import Foundation

/// Reads upcoming events from Apple Calendar so activities can be created on an
/// iPhone, iPad, Mac or icloud.com instead of being typed on the watch.
///
/// Event mapping:
///   - Title    -> activity name. A leading emoji ("🧪 Science Lab") becomes the icon.
///   - Location -> activity location.
///   - Notes    -> instruction steps, one step per line.
///   - Start    -> activity time.
///
/// If a calendar named "TripleT" exists, only that calendar is used. Otherwise
/// every regular calendar is used (birthdays and subscribed calendars are skipped).
@MainActor
final class CalendarSync {
    static let shared = CalendarSync()
    static let preferredCalendarName = "TripleT"
    private static let daysAhead = 14

    let store = EKEventStore()

    enum AccessResult {
        case granted, denied
    }

    func requestAccess() async -> AccessResult {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess:
            return .granted
        case .notDetermined:
            let granted = (try? await store.requestFullAccessToEvents()) ?? false
            return granted ? .granted : .denied
        default:
            return .denied
        }
    }

    /// Returns activities for timed events from now (minus 15 minutes) to two weeks ahead.
    func fetchActivities() -> (activities: [SchoolActivity], sourceDescription: String) {
        let all = store.calendars(for: .event)
        let preferred = all.filter {
            $0.title.caseInsensitiveCompare(Self.preferredCalendarName) == .orderedSame
        }
        let calendars: [EKCalendar]
        let description: String
        if !preferred.isEmpty {
            calendars = preferred
            description = "\"\(Self.preferredCalendarName)\" calendar"
        } else {
            calendars = all.filter { $0.type != .birthday && $0.type != .subscription }
            description = "all calendars"
        }
        guard !calendars.isEmpty else { return ([], description) }

        let start = Date().addingTimeInterval(-900)
        let end = Calendar.current.date(byAdding: .day, value: Self.daysAhead, to: Date())
            ?? Date().addingTimeInterval(Double(Self.daysAhead) * 86_400)
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: calendars)
        let activities = store.events(matching: predicate)
            .filter { !$0.isAllDay }
            .map(Self.activity(from:))
            .sorted { $0.time < $1.time }
        return (activities, description)
    }

    private static func activity(from event: EKEvent) -> SchoolActivity {
        let (emoji, name) = splitLeadingEmoji(event.title ?? "")
        let location = (event.location ?? "")
            .components(separatedBy: .newlines).first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let noteLines = (event.notes ?? "")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        // A line like "image: enrique" links a photo uploaded on the images website.
        let imageName = noteLines.lazy
            .filter { $0.lowercased().hasPrefix("image:") }
            .map { String($0.dropFirst("image:".count)).trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
        let instruction = noteLines
            .filter { !$0.lowercased().hasPrefix("image:") }
            .map { line in
                // Allow "- step", "• step" or "1. step" style lists in the notes.
                var trimmed = Substring(line)
                while let first = trimmed.first, "-•*".contains(first) || first == " " {
                    trimmed = trimmed.dropFirst()
                }
                return String(trimmed)
            }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        // Recurring events share an identifier, so include the start date to keep
        // each occurrence's completion state separate.
        let key = "\(event.calendarItemIdentifier)|\(event.startDate.timeIntervalSince1970)"
        return SchoolActivity(
            id: stableUUID(for: key),
            name: name.isEmpty ? "Activity" : name,
            emoji: emoji ?? "📅",
            time: event.startDate,
            location: location,
            instruction: instruction,
            isFromCalendar: true,
            imageName: imageName
        )
    }

    private static func splitLeadingEmoji(_ title: String) -> (String?, String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first,
            let scalar = first.unicodeScalars.first,
            scalar.properties.isEmojiPresentation
                || (scalar.properties.isEmoji && first.unicodeScalars.count > 1)
        else {
            return (nil, trimmed)
        }
        let rest = trimmed.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
        return (String(first), rest)
    }

    private static func stableUUID(for key: String) -> UUID {
        let digest = Array(SHA256.hash(data: Data(key.utf8)))
        return UUID(uuid: (
            digest[0], digest[1], digest[2], digest[3], digest[4], digest[5],
            digest[6], digest[7], digest[8], digest[9], digest[10], digest[11],
            digest[12], digest[13], digest[14], digest[15]
        ))
    }
}
