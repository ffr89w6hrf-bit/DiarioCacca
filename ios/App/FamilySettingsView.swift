import SwiftUI
import CloudKit
import UIKit

@MainActor
final class FamilyInviteBridge: ObservableObject {
    static let shared = FamilyInviteBridge()
    @Published var pending: CKShare.Metadata?
}

class FamilySceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata { FamilyInviteBridge.shared.pending = metadata }
    }
    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        FamilyInviteBridge.shared.pending = metadata
    }
}
class FamilyAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = FamilySceneDelegate.self
        return config
    }
    func application(_ application: UIApplication, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        FamilyInviteBridge.shared.pending = metadata
    }
}

struct FamilySettingsView: View {
    @EnvironmentObject var store: DiaryStore
    @EnvironmentObject var family: FamilySync
    @State private var enableID: UUID?
    @State private var resolveID: UUID?
    @State private var showJoin = false
    @State private var inviteURL = ""
    @State private var author = ""
    
    var body: some View {
        List {
            Section {
                if store.data.profiles.isEmpty {
                    Text("Crea un profilo oppure accetta un invito.")
                        .foregroundStyle(.secondary)
                }
                ForEach(store.data.profiles) { profile in
                    VStack(alignment: .leading, spacing: 8) {
                        Label(profile.name, systemImage: "person.crop.circle").font(.headline)
                        if let link = store.data.links.first(where: { $0.profileID == profile.id }) {
                            Label(link.isOwner ? "Diario condiviso da te" : "Diario familiare", systemImage: "person.2.fill")
                                .font(.subheadline).foregroundStyle(.secondary)
                            Text(family.status[profile.id] ?? "In attesa di sincronizzazione")
                                .font(.caption).foregroundStyle(.secondary)
                            if let date = link.lastSync { Text("Ultimo salvataggio sincronizzato: " + date.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(.secondary) }
                            if family.conflicts[profile.id] != nil {
                                Button("Risolvi conflitto") { resolveID = profile.id }.tint(.orange)
                            }
                            Button { Task { await family.manage(profile.id) } } label: {
                                Label(link.isOwner ? "Invita o gestisci familiari" : "Gestisci accesso", systemImage: "person.2.badge.gearshape")
                            }
                        } else {
                            Label("Solo su questo dispositivo", systemImage: "lock").font(.caption).foregroundStyle(.secondary)
                            Button { enableID = profile.id } label: {
                                Label("Condividi questo profilo", systemImage: "person.badge.plus")
                            }
                        }
                    }.buttonStyle(.borderless)
                }
            } header: { Text("Profili da condividere") } footer: {
                Text("Ogni profilo condiviso include tutto il suo storico, comprese le note e i dettagli. Gli altri profili, le preferenze e i promemoria restano sul dispositivo.")
            }
            Section {
                Button { showJoin = true } label: { Label("Unisciti tramite invito", systemImage: "person.crop.circle.badge.plus") }
                Button { Task { await family.syncAll() } } label: { Label("Sincronizza adesso", systemImage: "arrow.triangle.2.circlepath") }
                    .disabled(store.data.links.isEmpty)
                if family.busy { ProgressView("Operazione iCloud…") }
            } footer: { Text("Quando l'app è aperta, aggiorna automaticamente i profili collegati. Senza connessione puoi continuare a registrare; le modifiche saranno inviate quando iCloud sarà di nuovo disponibile.") }
            Section("Nome di chi registra (facoltativo)") {
                TextField("Es. Mamma o Papà", text: $author)
                Button("Salva nome") {
                    let value = String(author.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
                    store.change { $0.familyAuthor = value.isEmpty ? nil : value }
                }
                Text("Il nome sarà visibile nelle nuove registrazioni dei profili condivisi.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Privacy") {
                Text("Solo le persone invitate con il loro account Apple possono accedere. Gli invitati con modifica possono anche cancellare registrazioni. Non inviare link pubblici o backup a persone non autorizzate.")
                Text("Nella gestione Apple puoi revocare l'accesso o uscire dal gruppo. La revoca interrompe le sincronizzazioni, ma non elimina eventuali copie locali, esportazioni o screenshot già ottenuti.")
            }.font(.footnote).foregroundStyle(.secondary)
        }
        .navigationTitle("In famiglia")
        .disabled(family.busy || store.blocked)
        .onAppear { author = store.data.familyAuthor ?? "" }
        .confirmationDialog("Condividere questo profilo?", isPresented: Binding(get: { enableID != nil }, set: { if !$0 { enableID = nil } }), titleVisibility: .visible, presenting: enableID) { id in
            Button("Attiva condivisione privata") { Task { await family.startSharing(id) } }
            Button("Annulla", role: .cancel) {}
        } message: { id in
            Text("Lo storico completo di " + (store.data.profiles.first(where: { $0.id == id })?.name ?? "questo profilo") + ", incluse eventuali informazioni di salute, verrà salvato su iCloud. Potrai invitare solo familiari autorizzati.")
        }
        .confirmationDialog("Modifiche contemporanee", isPresented: Binding(get: { resolveID != nil }, set: { if !$0 { resolveID = nil } }), titleVisibility: .visible, presenting: resolveID) { id in
            Button("Mantieni questo iPhone nei conflitti") { Task { await family.resolve(id, preference: .local) } }
            Button("Usa iCloud nei conflitti") { Task { await family.resolve(id, preference: .cloud) } }
            Button("Annulla", role: .cancel) {}
        } message: { id in
            Text("Ci sono \(family.conflicts[id] ?? 0) modifiche incompatibili. Le altre registrazioni vengono unite; la scelta sostituirà solo le modifiche in conflitto. Prima puoi esportare un backup della copia locale.")
        }
        .alert("Invito familiare", isPresented: $showJoin) {
            TextField("Link iCloud", text: $inviteURL).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Apri invito") { let url = inviteURL; inviteURL = ""; Task { await family.fetchInvitation(url) } }
            Button("Annulla", role: .cancel) { inviteURL = "" }
        } message: { Text("Incolla il link privato ricevuto dal familiare.") }
    }
}
