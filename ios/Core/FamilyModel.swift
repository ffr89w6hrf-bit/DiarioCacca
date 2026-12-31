import Foundation

/// Only the selected profile and its events enter the shared record.
struct FamilySnapshot: Codable, Equatable {
    var version = 1
    var profile: ChildProfile
    var events: [DiaryEvent]
    
    init(profile: ChildProfile, events: [DiaryEvent]) {
        self.profile = profile
        self.events = events.sorted { $0.id < $1.id }
    }
    init?(data: DiaryData, profileID: UUID) {
        guard let profile = data.profiles.first(where: { $0.id == profileID }) else { return nil }
        self.init(profile: profile, events: data.events.filter { $0.profileID == profileID })
    }
    func validate() throws {
        guard version == 1, events.allSatisfy({ $0.profileID == profile.id }) else { throw DiaryError.invalidFile }
        try DiaryData(profiles: [profile], events: events).validate()
    }
    func normalized() -> Self { .init(profile: profile, events: events) }
}

/// Local-only coordination data. Never included in exports or shared snapshots.
struct FamilyLink: Codable, Equatable, Identifiable {
    var profileID: UUID
    var account: String
    var zoneName: String
    var ownerName: String
    var isOwner: Bool
    var baseline: FamilySnapshot?
    var lastSync: Date?
    var id: UUID { profileID }
}

enum FamilyPreference: Equatable { case local, cloud }
struct FamilyMerge {
    var snapshot: FamilySnapshot
    var conflictCount: Int

    /// Three-way comparison includes removed events (nil) and never relies on device clocks.
    /// No conflict result is committed until the user selects a preference.
    static func compare(base: FamilySnapshot?, local: FamilySnapshot, cloud: FamilySnapshot,
                        preference: FamilyPreference? = nil) throws -> FamilyMerge {
        try local.validate(); try cloud.validate(); try base?.validate()
        guard local.profile.id == cloud.profile.id, base == nil || base?.profile.id == local.profile.id else {
            throw DiaryError.invalidFile
        }
        var conflicts = 0
        func pick<T: Equatable>(_ b: T?, _ l: T?, _ c: T?) -> T? {
            if l == c { return l }
            if l == b { return c }
            if c == b { return l }
            conflicts += 1
            return preference == .cloud ? c : l
        }
        let profile = pick(base?.profile, local.profile, cloud.profile) ?? local.profile
        let b = Dictionary(uniqueKeysWithValues: (base?.events ?? []).map { ($0.id, $0) })
        let l = Dictionary(uniqueKeysWithValues: local.events.map { ($0.id, $0) })
        let c = Dictionary(uniqueKeysWithValues: cloud.events.map { ($0.id, $0) })
        let ids = Set(b.keys).union(l.keys).union(c.keys).sorted()
        let events = ids.compactMap { pick(b[$0], l[$0], c[$0]) }
        return FamilyMerge(snapshot: FamilySnapshot(profile: profile, events: events), conflictCount: conflicts)
    }
}
