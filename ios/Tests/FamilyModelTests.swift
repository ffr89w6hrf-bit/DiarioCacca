import XCTest
@testable import DiarioBimbiCore

final class FamilyModelTests: XCTestCase {
    let profile = ChildProfile(name: "Profilo di prova")
    func testIndependentOfflineAddsAndDelete() throws {
        let old = DiaryEvent(profileID: profile.id, day: "2026-12-01", kind: .bowel)
        let a = DiaryEvent(profileID: profile.id, day: "2026-12-02", kind: .bellyPain)
        let b = DiaryEvent(profileID: profile.id, day: "2026-12-03", kind: .medicine)
        let base = FamilySnapshot(profile: profile, events: [old])
        let local = FamilySnapshot(profile: profile, events: [a])
        let cloud = FamilySnapshot(profile: profile, events: [old, b])
        let merged = try FamilyMerge.compare(base: base, local: local, cloud: cloud)
        XCTAssertEqual(merged.conflictCount, 0)
        XCTAssertEqual(Set(merged.snapshot.events.map(\.id)), Set([a.id, b.id]))
        XCTAssertNil(merged.snapshot.events.first?.bristol)
    }
    func testParallelEditConflictAndExplicitPreference() throws {
        let original = DiaryEvent(profileID: profile.id, day: "2026-12-01", kind: .bowel)
        var a = original; a.note = "Nota A"
        var b = original; b.note = "Nota B"
        let other = DiaryEvent(profileID: profile.id, day: "2026-12-03", kind: .note)
        let base = FamilySnapshot(profile: profile, events: [original])
        let local = FamilySnapshot(profile: profile, events: [a])
        let cloud = FamilySnapshot(profile: profile, events: [b, other])
        XCTAssertEqual(try FamilyMerge.compare(base: base, local: local, cloud: cloud).conflictCount, 1)
        let resolved = try FamilyMerge.compare(base: base, local: local, cloud: cloud, preference: .cloud)
        XCTAssertEqual(resolved.snapshot.events.first(where: { $0.id == original.id })?.note, "Nota B")
        XCTAssertTrue(resolved.snapshot.events.contains(other))
        let deleted = FamilySnapshot(profile: profile, events: [])
        XCTAssertEqual(try FamilyMerge.compare(base: base, local: deleted, cloud: cloud).conflictCount, 1)
    }
    func testInitialJoinAndPrivacy() throws {
        let other = ChildProfile(name: "Non condiviso")
        let a = DiaryEvent(profileID: profile.id, day: "2026-12-02", kind: .bowel)
        let b = DiaryEvent(profileID: other.id, day: "2026-12-03", kind: .note)
        var data = DiaryData(profiles: [profile, other], events: [a, b])
        let snapshot = try XCTUnwrap(FamilySnapshot(data: data, profileID: profile.id))
        XCTAssertEqual(snapshot.events, [a])
        XCTAssertThrowsError(try FamilySnapshot(profile: profile, events: [b]).validate())
        data.familyLinks = [FamilyLink(profileID: profile.id, account: "test", zoneName: "test", ownerName: "test", isOwner: true, baseline: snapshot)]
        data.familyAuthor = "Nome test"
        try data.validate()
        let backup = data.portableBackup()
        XCTAssertTrue(backup.links.isEmpty)
        XCTAssertNil(backup.familyAuthor)
        XCTAssertEqual(backup.events, [a, b])
        let cloud = FamilySnapshot(profile: profile, events: [])
        XCTAssertEqual(try FamilyMerge.compare(base: nil, local: snapshot, cloud: cloud).snapshot.events, [a])
    }
    func testUnlinkedV1Decodes() throws {
        let bytes = Data(#"{"schemaVersion":1,"profiles":[],"events":[],"enabledKinds":["bowel"],"showBristol":false,"reminderEnabled":false,"reminderHour":20,"reminderMinute":0}"#.utf8)
        let decoded = try JSONDecoder().decode(DiaryData.self, from: bytes)
        XCTAssertTrue(decoded.links.isEmpty)
        XCTAssertNil(decoded.familyAuthor)
        XCTAssertFalse(decoded.showBristol)
        try decoded.validate()
    }
}
