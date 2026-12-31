import Foundation
import SwiftUI
import UserNotifications
import UniformTypeIdentifiers

@MainActor
final class DiaryStore: ObservableObject {
    @Published private(set) var data = DiaryData()
    @Published var errorMessage: String?
    @Published private(set) var blocked = false
    private let file: URL

    init() {
        let root = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
        let folder = root.appendingPathComponent("DiarioBimbi",isDirectory:true)
        file = folder.appendingPathComponent("diario.json")
        do {
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            // Backups are explicit exports; do not silently send this diary to system cloud backup.
            var protectedFolder = folder
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try protectedFolder.setResourceValues(values)
            if FileManager.default.fileExists(atPath:file.path) {
                let stored = try JSONDecoder().decode(DiaryData.self,from:Data(contentsOf:file))
                try stored.validate()
                data = stored
            }
        } catch {
            blocked = true
            errorMessage = "Impossibile leggere il diario. Il file originale non verrà sovrascritto."
        }
    }
    var profile: ChildProfile? { data.profiles.first(where:{ $0.id == data.selectedProfileID }) ?? data.profiles.first }
    var events: [DiaryEvent] { data.events.filter { $0.profileID == profile?.id } }
    func save(_ candidate: DiaryData) throws {
        guard !blocked else { throw DiaryError.readOnly }
        try candidate.validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try encoder.encode(candidate).write(to:file,options:[.atomic,.completeFileProtection])
        data = candidate
    }
    @discardableResult
    func change(_ operation: (inout DiaryData) -> Void) -> Bool {
        do {
            var next = data; operation(&next); try save(next); return true
        } catch { errorMessage = error.localizedDescription; return false }
    }
    func addProfile(_ name: String) {
        let name = name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let profile = ChildProfile(name:String(name.prefix(100)))
        change { $0.profiles.append(profile); $0.selectedProfileID = profile.id }
    }
    func select(_ id: UUID) { change { $0.selectedProfileID = id } }
    @discardableResult
    func quickAdd(_ kind: EventKind, day: Date) -> Bool {
        guard let profile else { errorMessage = "Crea prima un profilo."; return false }
        let current = Calendar.current.isDateInToday(day)
        let event = DiaryEvent(profileID:profile.id,day:DayKey.make(day),time:current ? DayKey.time(Date()) : nil,kind:kind,registeredBy:data.familyAuthor)
        return change { $0.events.append(event) }
    }
    @discardableResult
    func update(_ event: DiaryEvent) -> Bool {
        change { data in
            if let i = data.events.firstIndex(where:{ $0.id == event.id }) { data.events[i] = event }
            else { var added = event; added.registeredBy = data.familyAuthor; data.events.append(added) }
        }
    }
    func remove(_ event: DiaryEvent) {
        guard data.events.first(where: { $0.id == event.id }) == event else {
            errorMessage = "Registrazione modificata da un altro dispositivo. Controllala prima di eliminarla."; return
        }
        change { $0.events.removeAll { $0.id == event.id } }
    }
    func backup() throws -> Data {
        guard !blocked else { throw DiaryError.readOnly }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        return try encoder.encode(data.portableBackup())
    }
    func previewImport(_ bytes: Data, profileID: UUID?) throws -> ImportSummary {
        guard !blocked else { throw DiaryError.readOnly }
        var copy = data
        return try Migration.importFile(bytes,into:&copy,profileID:profileID)
    }
    func importData(_ bytes: Data, profileID: UUID?) throws -> ImportSummary {
        var copy = data
        let result = try Migration.importFile(bytes,into:&copy,profileID:profileID)
        try save(copy); return result
    }
    func setReminder(enabled: Bool, hour: Int, minute: Int) async {
        let center = UNUserNotificationCenter.current()
        do {
            if enabled {
                let granted = try await center.requestAuthorization(options:[.alert,.sound])
                guard granted else { errorMessage = "Autorizza le notifiche nelle Impostazioni di iPhone."; return }
                let content = UNMutableNotificationContent()
                content.title = "Diario Bimbi"
                content.body = "Vuoi aggiornare il diario?"
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching:DateComponents(hour:hour,minute:minute),repeats:true)
                try await center.add(UNNotificationRequest(identifier:"daily-reminder",content:content,trigger:trigger))
                if !change({ $0.reminderEnabled = true; $0.reminderHour = hour; $0.reminderMinute = minute }) {
                    center.removePendingNotificationRequests(withIdentifiers:["daily-reminder"])
                }
            } else {
                if change({ $0.reminderEnabled = false }) {
                    center.removePendingNotificationRequests(withIdentifiers:["daily-reminder"])
                }
            }
        } catch { errorMessage = error.localizedDescription }
    }
}

struct ExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json,.pdf] }
    var bytes: Data
    init(bytes: Data) { self.bytes = bytes }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw DiaryError.invalidFile }
        self.bytes = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents:bytes) }
}
