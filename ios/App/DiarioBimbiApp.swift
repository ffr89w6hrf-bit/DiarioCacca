import SwiftUI

@main
struct DiarioBimbiApp: App {
    @StateObject private var store = DiaryStore()
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environment(\.locale,Locale(identifier:"it_IT"))
                .tint(Color(red:0.21,green:0.44,blue:0.36))
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: DiaryStore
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
        .alert("Diario Bimbi",isPresented:Binding(get:{store.errorMessage != nil},set:{if !$0 { store.errorMessage = nil }})) {
            Button("OK",role:.cancel) { store.errorMessage = nil }
        } message: { Text(store.errorMessage ?? "") }
    }
}
