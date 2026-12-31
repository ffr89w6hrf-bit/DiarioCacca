import SwiftUI

@main
struct DiarioBimbiApp: App {
    @UIApplicationDelegateAdaptor(FamilyAppDelegate.self) private var appDelegate
    @StateObject private var store: DiaryStore
    @StateObject private var family: FamilySync
    init() {
        let store = DiaryStore()
        _store = StateObject(wrappedValue: store)
        _family = StateObject(wrappedValue: FamilySync(store: store))
    }
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(family)
                .environment(\.locale,Locale(identifier:"it_IT"))
                .tint(Color(red:0.21,green:0.44,blue:0.36))
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: DiaryStore
    @EnvironmentObject var family: FamilySync
    @Environment(\.scenePhase) var scenePhase
    var body: some View {
        TabView {
            NavigationStack { DiaryView() }.tabItem { Label("Diario",systemImage:"calendar") }
            NavigationStack { StatsView() }.tabItem { Label("Statistiche",systemImage:"chart.bar.xaxis") }
            NavigationStack { SettingsView() }.tabItem { Label("Impostazioni",systemImage:"gearshape") }
        }
        .overlay {
            if scenePhase != .active {
                Rectangle().fill(.regularMaterial).ignoresSafeArea()
                    .overlay { Image(systemName:"lock.shield").font(.largeTitle).accessibilityLabel("Diario protetto") }
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                await family.syncAll()
                do { try await Task.sleep(nanoseconds: 15_000_000_000) } catch { break }
            }
        }
        .onReceive(FamilyInviteBridge.shared.$pending) { metadata in
            if let metadata { family.receive(metadata); FamilyInviteBridge.shared.pending = nil }
        }
        .sheet(item: $family.shareSheet) { item in
            FamilyShareController(item: item, stopped: { family.sharingStopped(item.profileID) },
                                  failed: { family.message = "Impossibile aggiornare la condivisione iCloud." })
        }
        .alert("Unisciti al diario di famiglia", isPresented: Binding(get: { family.invitation != nil }, set: { if !$0 { family.invitation = nil } }), presenting: family.invitation) { metadata in
            Button("Accetta invito") { family.invitation = nil; Task { await family.accept(metadata) } }
            Button("Annulla", role: .cancel) { family.invitation = nil }
        } message: { _ in
            Text("Il profilo e il suo storico verranno salvati anche su questo dispositivo. Accetta solo se sei autorizzato dalla famiglia.")
        }
        .alert("Condivisione familiare", isPresented: Binding(get: { family.message != nil }, set: { if !$0 { family.message = nil } })) {
            Button("OK", role: .cancel) { family.message = nil }
        } message: { Text(family.message ?? "") }
        .alert("Diario Bimbi",isPresented:Binding(get:{store.errorMessage != nil},set:{if !$0 { store.errorMessage = nil }})) {
            Button("OK",role:.cancel) { store.errorMessage = nil }
        } message: { Text(store.errorMessage ?? "") }
    }
}
