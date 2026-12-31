import XCTest
@testable import DiarioBimbiCore

final class DiaryModelTests: XCTestCase {
    func testCalendarAndDates() {
        XCTAssertNil(DayKey.date("2026-02-29"))
        XCTAssertNil(DayKey.date("2026-4-01"))
        XCTAssertNotNil(DayKey.date("2024-02-29"))
        XCTAssertEqual(DayKey.days(from:"2026-03-28",to:"2026-03-30"),2)
        let days = DayKey.calendarDays(DayKey.date("2026-12-05")!)
        XCTAssertEqual(DayKey.make(days.first!),"2026-11-30")
        XCTAssertEqual(days.count,42)
    }
    func testOldDiaryExactCountsNotesAndNoInventedTimes() throws {
        let p = ChildProfile(name:"Test")
        var data = DiaryData(profiles:[p],selectedProfileID:p.id)
        let bytes = Data(#"{"2026-09-10":{"count":3,"note":"Nota test"},"2026-09-12":{"count":0,"note":"Solo nota"}}"#.utf8)
        let result = try Migration.importFile(bytes,into:&data,profileID:p.id)
        XCTAssertEqual(result.added,2)
        XCTAssertEqual(data.events.first?.count,3)
        XCTAssertEqual(data.events.first?.note,"Nota test")
        XCTAssertNil(data.events.first?.time)
        XCTAssertNil(data.events.first?.bristol)
        XCTAssertEqual(data.events.last?.kind,.note)
        let repeatResult = try Migration.importFile(bytes,into:&data,profileID:p.id)
        XCTAssertEqual(repeatResult.duplicates,2)
        XCTAssertEqual(data.events.count,2)
        let changed = Data(#"{"2026-09-10":{"count":4,"note":"Edited"}}"#.utf8)
        let conflict = try Migration.importFile(changed,into:&data,profileID:p.id)
        XCTAssertEqual(conflict.conflicts,1)
        XCTAssertEqual(data.events.first?.count,3)
    }
    func testInvalidImportDoesNotMutate() throws {
        let p = ChildProfile(name:"Test")
        var data = DiaryData(profiles:[p],selectedProfileID:p.id)
        let before = data
        XCTAssertThrowsError(try Migration.importFile(Data(#"{"2026-02-30":{"count":1,"note":""}}"#.utf8),into:&data,profileID:p.id))
        XCTAssertEqual(data,before)
    }
    func testBackupRoundTripAndOptionalBristol() throws {
        let p = ChildProfile(name:"Test")
        let event = DiaryEvent(profileID:p.id,day:"2026-12-02",kind:.bowel)
        let original = DiaryData(profiles:[p],events:[event],selectedProfileID:p.id)
        let bytes = try JSONEncoder().encode(original)
        XCTAssertEqual(try JSONDecoder().decode(DiaryData.self,from:bytes),original)
        var empty = DiaryData()
        XCTAssertEqual(try Migration.importFile(bytes,into:&empty,profileID:nil).added,1)
        XCTAssertEqual(empty.events,[event]); XCTAssertNil(empty.events.first?.bristol)
        XCTAssertEqual(try Migration.importFile(bytes,into:&empty,profileID:nil).duplicates,1)
    }
    func testStats() {
        let id = UUID()
        let events = [
            DiaryEvent(profileID:id,day:"2026-12-01",kind:.bowel,count:2),
            DiaryEvent(profileID:id,day:"2026-12-04",kind:.bowel),
            DiaryEvent(profileID:id,day:"2026-12-04",kind:.attempt),
            DiaryEvent(profileID:id,day:"2026-12-05",kind:.bowel)
        ]
        let s = DiaryStats(events:events,today:"2026-12-06")
        XCTAssertEqual(s.daysSinceLast,1)
        XCTAssertEqual(s.averageGap,2)
        XCTAssertEqual(s.count(.bowel,from:"2026-12-01",through:"2026-12-06"),4)
        XCTAssertEqual(s.count(.attempt,from:"2026-12-01",through:"2026-12-06"),1)
    }
}
