import CloudKit
import SwiftUI
import UIKit

private enum FamilyFailure: LocalizedError {
    case unavailable, accountChanged, invalidShare, publicShare, conflict(Int), localChanged, tooLarge
    var errorDescription: String? {
        switch self {
        case .unavailable: return "iCloud non disponibile. Il diario locale resta salvato."
        case .accountChanged: return "Account iCloud diverso. Sincronizzazione sospesa."
        case .invalidShare: return "Invito o profilo non valido, oppure accesso non disponibile."
        case .publicShare: return "La condivisione non è privata. Sincronizzazione sospesa."
        case .conflict(let n): return "\(n) modifiche in conflitto. Scegli come risolverle."
        case .localChanged: return "Diario modificato durante la sincronizzazione. Riprova."
        case .tooLarge: return "Diario troppo grande per la sincronizzazione (20 MB). Conserva il backup locale."
        }
    }
}

@MainActor
final class FamilySync: ObservableObject {
    static let containerID = "iCloud.com.gmigazzi.diariobimbi"
    private lazy var container = CKContainer(identifier: Self.containerID)
    let store: DiaryStore
    @Published private(set) var busy = false
    @Published private(set) var status: [UUID: String] = [:]
    @Published private(set) var conflicts: [UUID: Int] = [:]
    private var conflictInputs: [UUID: (FamilySnapshot, FamilySnapshot)] = [:]
    @Published var shareSheet: ShareSheetItem?
    @Published var invitation: CKShare.Metadata?
    @Published var message: String?
    
    init(store: DiaryStore) { self.store = store }
    private func account() async throws -> String {
        guard try await container.accountStatus() == .available else { throw FamilyFailure.unavailable }
        return try await container.userRecordID().recordName
    }
    private func zone(_ link: FamilyLink) -> CKRecordZone.ID {
        CKRecordZone.ID(zoneName: link.zoneName, ownerName: link.ownerName)
    }
    private func database(_ link: FamilyLink) -> CKDatabase {
        link.isOwner ? container.privateCloudDatabase : container.sharedCloudDatabase
    }
    private func snapshotID(_ link: FamilyLink) -> CKRecord.ID {
        CKRecord.ID(recordName: "diary-v1", zoneID: zone(link))
    }
    private func shareID(_ link: FamilyLink) -> CKRecord.ID {
        CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zone(link))
    }
    private func fetchedShare(_ link: FamilyLink) async throws -> CKShare {
        guard let share = try await database(link).record(for: shareID(link)) as? CKShare else { throw FamilyFailure.invalidShare }
        guard share.publicPermission == .none else { throw FamilyFailure.publicShare }
        return share
    }
    private func decode(_ record: CKRecord) throws -> FamilySnapshot {
        guard record.recordType == "FamilyDiaryV1", let asset = record["payload"] as? CKAsset,
              let url = asset.fileURL else { throw FamilyFailure.invalidShare }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? -1
        guard size >= 0, size <= 20 * 1024 * 1024 else { throw FamilyFailure.tooLarge }
        let snapshot = try JSONDecoder().decode(FamilySnapshot.self, from: Data(contentsOf: url))
        try snapshot.validate()
        return snapshot.normalized()
    }
    private func upload(_ snapshot: FamilySnapshot, record: CKRecord, db: CKDatabase) async throws {
        try snapshot.validate()
        let encoder = JSONEncoder()
        let bytes = try encoder.encode(snapshot)
        guard bytes.count <= 20 * 1024 * 1024 else { throw FamilyFailure.tooLarge }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try bytes.write(to: url, options: [.atomic, .completeFileProtection])
        // CKAsset is encrypted by CloudKit. No child names in record identifiers or share title.
        record["payload"] = CKAsset(fileURL: url)
        let result = try await db.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged, atomically: true)
        guard let saved = result.saveResults[record.recordID] else { throw FamilyFailure.invalidShare }
        _ = try saved.get()
    }
    private func put(_ snapshot: FamilySnapshot, link: FamilyLink, select: Bool = false) throws {
        var next = store.data
        let id = snapshot.profile.id
        guard id == link.profileID else { throw FamilyFailure.invalidShare }
        if let index = next.profiles.firstIndex(where: { $0.id == id }) { next.profiles[index] = snapshot.profile }
        else { next.profiles.append(snapshot.profile) }
        next.events.removeAll { $0.profileID == id }
        next.events.append(contentsOf: snapshot.events)
        var links = next.links.filter { $0.profileID != id }
        links.append(link); next.familyLinks = links
        if select || next.selectedProfileID == nil { next.selectedProfileID = id }
        try store.save(next)
    }
    private func getLink(_ id: UUID) -> FamilyLink? { store.data.links.first { $0.profileID == id } }
    private func explain(_ error: Error) -> String {
        if let failure = error as? FamilyFailure { return failure.localizedDescription }
        if let ck = error as? CKError {
            switch ck.code {
            case .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited, .zoneBusy:
                return "Connessione/iCloud temporaneamente non disponibile. Riproverà; dati locali salvi."
            case .notAuthenticated: return "Accedi a iCloud nelle impostazioni di iPhone."
            case .permissionFailure, .unknownItem, .zoneNotFound, .userDeletedZone:
                return "Accesso iCloud non disponibile o condivisione terminata. Copia locale conservata."
            case .serverRecordChanged: return "Un familiare ha aggiornato il diario. Riproverà."
            case .quotaExceeded: return "Spazio iCloud insufficiente. Copia locale conservata."
            default: break
            }
        }
        return "Sincronizzazione non completata. Nessun dato locale eliminato."
    }

    /// Called only following an explicit user confirmation for this profile.
    func startSharing(_ profileID: UUID) async {
        guard !busy, !store.blocked, getLink(profileID) == nil,
              let initial = FamilySnapshot(data: store.data, profileID: profileID) else { return }
        busy = true; defer { busy = false }
        do {
            let user = try await account()
            // Unique zone per activation; retries cannot overwrite a previously shared or unlinked diary.
            let zoneID = CKRecordZone.ID(zoneName: "diario-" + UUID().uuidString, ownerName: CKCurrentUserDefaultName)
            let db = container.privateCloudDatabase
            _ = try await db.save(CKRecordZone(zoneID: zoneID))
            var link = FamilyLink(profileID: profileID, account: user, zoneName: zoneID.zoneName, ownerName: zoneID.ownerName,
                                  isOwner: true, baseline: initial, lastSync: Date())
            guard try await account() == user else { throw FamilyFailure.accountChanged }
            let record = CKRecord(recordType: "FamilyDiaryV1", recordID: snapshotID(link))
            try await upload(initial, record: record, db: db)
            guard try await account() == user else { throw FamilyFailure.accountChanged }
            let share = CKShare(recordZoneID: zoneID)
            share.publicPermission = .none
            share[CKShare.SystemFieldKey.title] = "Diario Bimbi" as CKRecordValue
            guard let savedShare = try await db.save(share) as? CKShare else { throw FamilyFailure.invalidShare }
            // Preserve any local changes entered while the invitation was being prepared.
            guard try await account() == user, let current = FamilySnapshot(data: store.data, profileID: profileID) else {
                throw FamilyFailure.accountChanged
            }
            link.lastSync = Date()
            try put(current, link: link)
            status[profileID] = "Condivisione attiva"
            shareSheet = ShareSheetItem(share: savedShare, container: container, profileID: profileID)
        } catch { message = explain(error) }
    }

    func manage(_ profileID: UUID) async {
        guard !busy, let link = getLink(profileID) else { return }
        busy = true; defer { busy = false }
        do {
            guard try await account() == link.account else { throw FamilyFailure.accountChanged }
            let share = try await fetchedShare(link)
            shareSheet = ShareSheetItem(share: share, container: container, profileID: profileID)
        } catch { message = explain(error) }
    }

    /// The controller already ended access on the server. Retain the local diary, detach coordination metadata.
    func sharingStopped(_ id: UUID) {
        var next = store.data
        next.familyLinks = next.links.filter { $0.profileID != id }
        do { try store.save(next); status[id] = nil; conflicts[id] = nil }
        catch { message = "Accesso terminato; impossibile aggiornare il collegamento locale." }
    }

    func fetchInvitation(_ string: String) async {
        guard !busy, let url = URL(string: string.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https", url.host == "www.icloud.com" || url.host == "icloud.com" else {
            message = "Incolla un link di invito iCloud valido."; return
        }
        busy = true; defer { busy = false }
        do { receive(try await container.shareMetadata(for: url)) }
        catch { message = explain(error) }
    }
    func receive(_ metadata: CKShare.Metadata) {
        guard metadata.containerIdentifier == Self.containerID,
              metadata.share.recordID.recordName == CKRecordNameZoneWideShare,
              metadata.share.publicPermission == .none else {
            message = "Invito non valido o non privato."; return
        }
        invitation = metadata
    }
    func accept(_ metadata: CKShare.Metadata) async {
        guard !busy, !store.blocked else { message = "Sincronizzazione in corso. Riapri l’invito e riprova."; return }
        busy = true; defer { busy = false }
        do {
            guard metadata.containerIdentifier == Self.containerID, metadata.share.publicPermission == .none else { throw FamilyFailure.invalidShare }
            let user = try await account()
            let accepted: CKShare
            if metadata.participantStatus == .accepted { accepted = metadata.share }
            else { accepted = try await container.accept(metadata) }
            let zoneID = accepted.recordID.zoneID
            let db = container.sharedCloudDatabase
            let record = try await db.record(for: CKRecord.ID(recordName: "diary-v1", zoneID: zoneID))
            let cloud = try decode(record)
            guard try await account() == user else { throw FamilyFailure.accountChanged }
            let profileID = cloud.profile.id
            if let existing = getLink(profileID) {
                guard existing.zoneName == zoneID.zoneName, existing.ownerName == zoneID.ownerName, existing.account == user else {
                    throw FamilyFailure.invalidShare
                }
                message = "Questo diario è già collegato."; return
            }
            let local = FamilySnapshot(data: store.data, profileID: profileID)
            let link = FamilyLink(profileID: profileID, account: user, zoneName: zoneID.zoneName, ownerName: zoneID.ownerName,
                                  isOwner: false, baseline: local == nil ? cloud : nil, lastSync: local == nil ? Date() : nil)
            // Do not overwrite any previously imported profile. First sync reconciles IDs and edits.
            try put(local ?? cloud, link: link, select: true)
            status[profileID] = "Diario familiare collegato"
        } catch { message = explain(error) }
    }

    func syncAll() async {
        guard !busy, !store.blocked, !store.data.links.isEmpty else { return }
        busy = true; defer { busy = false }
        do {
            let user = try await account()
            for link in store.data.links {
                guard !Task.isCancelled else { break }
                do { try await sync(link, user: user, preference: nil) }
                catch { status[link.profileID] = explain(error) }
            }
        } catch {
            for link in store.data.links { status[link.profileID] = explain(error) }
        }
    }
    func resolve(_ id: UUID, preference: FamilyPreference) async {
        guard !busy, let link = getLink(id) else { return }
        busy = true; defer { busy = false }
        do { try await sync(link, user: try await account(), preference: preference) }
        catch { status[id] = explain(error) }
    }
    private func sync(_ link: FamilyLink, user: String, preference: FamilyPreference?) async throws {
        let id = link.profileID
        guard user == link.account else { throw FamilyFailure.accountChanged }
        let share = try await fetchedShare(link)
        let record = try await database(link).record(for: snapshotID(link))
        let cloud = try decode(record)
        guard getLink(id) == link, let local = FamilySnapshot(data: store.data, profileID: id) else { throw FamilyFailure.localChanged }
        // A conflict decision is valid only for the pair of versions the user was offered.
        if preference != nil {
            guard let shown = conflictInputs[id], shown.0 == local, shown.1 == cloud else {
                let fresh = try FamilyMerge.compare(base: link.baseline, local: local, cloud: cloud)
                conflicts[id] = fresh.conflictCount > 0 ? fresh.conflictCount : nil
                conflictInputs[id] = fresh.conflictCount > 0 ? (local, cloud) : nil
                message = "Le versioni sono cambiate. Controlla nuovamente il conflitto."
                throw FamilyFailure.localChanged
            }
        }
        let merged = try FamilyMerge.compare(base: link.baseline, local: local, cloud: cloud, preference: preference)
        if merged.conflictCount > 0 && preference == nil {
            conflicts[id] = merged.conflictCount
            conflictInputs[id] = (local, cloud)
            throw FamilyFailure.conflict(merged.conflictCount)
        }
        if merged.snapshot != cloud {
            guard link.isOwner || share.currentUserParticipant?.permission == .readWrite else {
                status[id] = "Accesso in sola lettura; modifica locale non inviata."; return
            }
            guard try await account() == user, getLink(id) == link else { throw FamilyFailure.accountChanged }
            try await upload(merged.snapshot, record: record, db: database(link))
        }
        // Never replace edits made during an asynchronous upload, or cross iCloud accounts.
        guard try await account() == user, getLink(id) == link,
              FamilySnapshot(data: store.data, profileID: id) == local else { throw FamilyFailure.localChanged }
        var updated = link
        updated.baseline = merged.snapshot
        updated.lastSync = Date()
        if local != merged.snapshot || link.baseline != merged.snapshot || link.lastSync == nil {
            try put(merged.snapshot, link: updated)
        }
        conflicts[id] = nil
        conflictInputs[id] = nil
        status[id] = "Aggiornato alle " + Date().formatted(date: .omitted, time: .shortened)
    }
}

struct ShareSheetItem: Identifiable {
    let share: CKShare
    let container: CKContainer
    let profileID: UUID
    var id: UUID { profileID }
}

struct FamilyShareController: UIViewControllerRepresentable {
    let item: ShareSheetItem
    let stopped: () -> Void
    let failed: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(stopped: stopped, failed: failed) }
    func makeUIViewController(context: Context) -> UICloudSharingController {
        let controller = UICloudSharingController(share: item.share, container: item.container)
        controller.availablePermissions = [.allowPrivate, .allowReadWrite]
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: UICloudSharingController, context: Context) {}
    class Coordinator: NSObject, UICloudSharingControllerDelegate {
        let stopped: () -> Void
        let failed: () -> Void
        init(stopped: @escaping () -> Void, failed: @escaping () -> Void) { self.stopped = stopped; self.failed = failed }
        func itemTitle(for csc: UICloudSharingController) -> String? { "Diario Bimbi" }
        func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: Error) { failed() }
        func cloudSharingControllerDidStopSharing(_ csc: UICloudSharingController) { stopped() }
    }
}
