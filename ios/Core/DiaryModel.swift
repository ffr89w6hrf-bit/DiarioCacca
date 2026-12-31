import Foundation

enum EventKind: String, Codable, CaseIterable, Identifiable {
    case bowel, attempt, leak, bellyPain, gas, medicine, water, food, fever, vomit, urine, sleep, note
    var id: String { rawValue }
    var title: String {
        switch self {
        case .bowel: return "Cacca"
        case .attempt: return "Tentativo fallito"
        case .leak: return "Perdita nelle mutandine"
        case .bellyPain: return "Mal di pancia"
        case .gas: return "Aria nella pancia"
        case .medicine: return "Farmaco"
        case .water: return "Acqua"
        case .food: return "Alimentazione"
        case .fever: return "Febbre"
        case .vomit: return "Vomito"
        case .urine: return "Pipì"
        case .sleep: return "Sonno"
        case .note: return "Annotazione"
        }
    }
    var emoji: String {
        switch self {
        case .bowel: return "💩"
        case .attempt: return "🚽"
        case .leak: return "🩲"
        case .bellyPain: return "😣"
        case .gas: return "💨"
        case .medicine: return "💊"
        case .water: return "💧"
        case .food: return "🍎"
        case .fever: return "🌡️"
        case .vomit: return "🤮"
        case .urine: return "💦"
        case .sleep: return "😴"
        case .note: return "📝"
        }
    }
    static let defaults: [Self] = [.bowel, .attempt, .leak, .bellyPain, .medicine, .note]
}

enum DayKey {
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "it_IT")
        c.firstWeekday = 2
        return c
    }
    static func make(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    static func date(_ key: String) -> Date? {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...9999).contains(y), (1...12).contains(m), (1...31).contains(d),
              let date = calendar.date(from: DateComponents(year:y, month:m, day:d, hour:12)),
              make(date) == key else { return nil }
        return date
    }
    static func time(_ date: Date) -> String {
        let c = calendar.dateComponents([.hour,.minute], from: date)
        return String(format: "%02d:%02d", c.hour!, c.minute!)
    }
    static func validTime(_ value: String) -> Bool {
        let p = value.split(separator: ":", omittingEmptySubsequences: false)
        guard p.count == 2, p[0].count == 2, p[1].count == 2, let h = Int(p[0]), let m = Int(p[1]) else { return false }
        return (0...23).contains(h) && (0...59).contains(m) && String(format:"%02d:%02d",h,m) == value
    }
    static func monthStart(_ date: Date) -> Date {
        calendar.date(from: calendar.dateComponents([.year,.month], from: date)) ?? date
    }
    static func calendarDays(_ month: Date) -> [Date] {
        let c = calendar, first = monthStart(month)
        let offset = (c.component(.weekday, from: first) + 5) % 7
        return (0..<42).compactMap { c.date(byAdding: .day, value: $0 - offset, to: first) }
    }
    static func days(from: String, to: String) -> Int? {
        guard let a = date(from), let b = date(to) else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for:a), to:calendar.startOfDay(for:b)).day
    }
}

struct ChildProfile: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
}

struct DiaryEvent: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var profileID: UUID
    var day: String
    var time: String? = nil
    var kind: EventKind
    var count: Int = 1
    var note: String = ""
    var bristol: Int? = nil
    var quantity: String? = nil
    var difficulty: String? = nil
    var assistance: String? = nil
    var legacy: Bool = false
    var registeredBy: String? = nil
    var detailLines: [String] {
        var lines: [String] = []
        if let bristol { lines.append("Bristol: tipo \(bristol)") }
        if let quantity { lines.append("Quantità: \(quantity)") }
        if let difficulty { lines.append("Difficoltà: \(difficulty)") }
        if let assistance { lines.append("Evacuazione: \(assistance)") }
        if !note.isEmpty { lines.append(note) }
        return lines
    }
}

struct DiaryData: Codable, Equatable {
    var schemaVersion = 1
    var profiles: [ChildProfile] = []
    var events: [DiaryEvent] = []
    var enabledKinds = EventKind.defaults
    var showBristol = false
    var selectedProfileID: UUID? = nil
    var reminderEnabled = false
    var reminderHour = 20
    var reminderMinute = 0
    var familyLinks: [FamilyLink]? = nil
    var familyAuthor: String? = nil

    var links: [FamilyLink] { familyLinks ?? [] }
    func portableBackup() -> Self {
        var copy = self; copy.familyLinks = nil; copy.familyAuthor = nil; return copy
    }

    func validate() throws {
        guard schemaVersion == 1, Set(profiles.map(\.id)).count == profiles.count,
              profiles.allSatisfy({ !$0.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && $0.name.count <= 100 }),
              Set(events.map(\.id)).count == events.count, enabledKinds.contains(.bowel),
              Set(enabledKinds).count == enabledKinds.count,
              (0...23).contains(reminderHour), (0...59).contains(reminderMinute),
              selectedProfileID == nil || profiles.contains(where: { $0.id == selectedProfileID })
        else { throw DiaryError.invalidFile }
        let profileIDs = Set(profiles.map(\.id))
        guard Set(links.map(\.profileID)).count == links.count,
              links.allSatisfy({ profileIDs.contains($0.profileID) && !$0.account.isEmpty && !$0.zoneName.isEmpty && !$0.ownerName.isEmpty && ($0.baseline == nil || $0.baseline?.profile.id == $0.profileID) }),
              familyAuthor.map({ $0.count <= 40 }) ?? true else { throw DiaryError.invalidFile }
        for link in links { try link.baseline?.validate() }
        for e in events {
            guard !e.id.isEmpty, e.id.count <= 200, profileIDs.contains(e.profileID),
                  DayKey.date(e.day) != nil, e.time.map(DayKey.validTime) ?? true,
                  (1...10000).contains(e.count), e.note.count <= 100000, e.registeredBy.map({ $0.count <= 40 }) ?? true,
                  e.bristol.map({ (1...7).contains($0) && e.kind == .bowel }) ?? true
            else { throw DiaryError.invalidFile }
        }
    }
}

enum DiaryError: LocalizedError {
    case invalidFile, tooLarge, missingProfile, readOnly
    var errorDescription: String? {
        switch self {
        case .invalidFile: return "Il file non è un backup valido o contiene dati non supportati."
        case .tooLarge: return "Il file supera il limite di 20 MB."
        case .missingProfile: return "Seleziona prima un profilo."
        case .readOnly: return "I dati locali non sono leggibili. Nessuna modifica è stata salvata."
        }
    }
}

struct ImportSummary: Equatable {
    var added = 0
    var duplicates = 0
    var conflicts = 0
    var profiles = 0
    var text: String { "\(added) registrazioni aggiunte, \(duplicates) già presenti, \(conflicts) in conflitto (non modificate), \(profiles) nuovi profili." }
}

enum Migration {
    struct LegacyDay: Decodable { let count: Int; let note: String }
    struct LegacyExport: Decodable { let format: String; let days: [String:LegacyDay] }
    static func decodeLegacy(_ data: Data, profileID: UUID) throws -> [DiaryEvent] {
        let decoder = JSONDecoder()
        let rows: [String:LegacyDay]
        if let wrapped = try? decoder.decode(LegacyExport.self, from: data) {
            guard wrapped.format == "diarioCaccaCalendarV1" else { throw DiaryError.invalidFile }
            rows = wrapped.days
        } else {
            rows = try decoder.decode([String:LegacyDay].self, from:data)
        }
        var events: [DiaryEvent] = []
        for (day, row) in rows.sorted(by: { $0.key < $1.key }) {
            guard DayKey.date(day) != nil, (0...10000).contains(row.count), row.note.count <= 100000 else { throw DiaryError.invalidFile }
            if row.count == 0 && row.note.isEmpty { continue }
            events.append(DiaryEvent(id:"legacy:\(profileID.uuidString):\(day)", profileID:profileID, day:day, kind:row.count > 0 ? .bowel : .note, count:max(1,row.count), note:row.note, legacy:true))
        }
        return events
    }

    /// Does not overwrite an existing registration or profile. Re-imports are idempotent.
    static func mergeEvents(_ incoming: [DiaryEvent], into data: inout DiaryData) -> ImportSummary {
        var report = ImportSummary()
        var existing = Dictionary(uniqueKeysWithValues: data.events.map { ($0.id,$0) })
        for event in incoming {
            if let old = existing[event.id] {
                if old == event { report.duplicates += 1 } else { report.conflicts += 1 }
            } else {
                data.events.append(event); existing[event.id] = event; report.added += 1
            }
        }
        return report
    }
    static func importFile(_ bytes: Data, into data: inout DiaryData, profileID: UUID?) throws -> ImportSummary {
        guard bytes.count <= 20 * 1024 * 1024 else { throw DiaryError.tooLarge }
        let decoder = JSONDecoder()
        var candidate = data
        let header = try JSONSerialization.jsonObject(with:bytes)
        let report: ImportSummary
        if let object = header as? [String:Any], object["schemaVersion"] != nil {
            let backup = try decoder.decode(DiaryData.self, from:bytes)
            try backup.validate()
            var newProfiles = 0
            let existing = Set(candidate.profiles.map(\.id))
            for profile in backup.profiles where !existing.contains(profile.id) {
                candidate.profiles.append(profile); newProfiles += 1
            }
            var result = mergeEvents(backup.events, into:&candidate)
            result.profiles = newProfiles
            if candidate.selectedProfileID == nil { candidate.selectedProfileID = candidate.profiles.first?.id }
            report = result
        } else {
            guard let profileID, candidate.profiles.contains(where: { $0.id == profileID }) else { throw DiaryError.missingProfile }
            report = mergeEvents(try decodeLegacy(bytes,profileID:profileID), into:&candidate)
        }
        try candidate.validate()
        data = candidate
        return report
    }
}

struct DiaryStats {
    let events: [DiaryEvent]
    let today: String
    var bowelEvents: [DiaryEvent] { events.filter { $0.kind == .bowel && $0.day <= today } }
    var lastDay: String? { bowelEvents.map(\.day).max() }
    var daysSinceLast: Int? { lastDay.flatMap { DayKey.days(from:$0,to:today) } }
    var averageGap: Double? {
        let days = Array(Set(bowelEvents.map(\.day))).sorted()
        guard days.count > 1, let first = days.first, let last = days.last, let total = DayKey.days(from:first,to:last) else { return nil }
        return Double(total) / Double(days.count - 1)
    }
    func count(_ kind: EventKind, from: String, through: String) -> Int {
        events.filter { $0.kind == kind && $0.day >= from && $0.day <= through }.reduce(0) { $0 + $1.count }
    }
}
