import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct StatsView: View {
    @EnvironmentObject var store: DiaryStore
    @State private var end = Date()
    @State private var start = DayKey.calendar.date(byAdding:.day,value:-29,to:Date()) ?? Date()
    @State private var includeNotes = false
    @State private var report = ExportDocument(bytes:Data())
    @State private var exporting = false
    private var startKey: String { DayKey.make(start) }
    private var endKey: String { DayKey.make(end) }
    private var range: [DiaryEvent] { store.events.filter { $0.day >= startKey && $0.day <= endKey } }
    private var stats: DiaryStats { DiaryStats(events:range,today:endKey) }
    private var valid: Bool { startKey <= endKey }
    private func count(_ kind:EventKind) -> Int { stats.count(kind,from:startKey,through:endKey) }
    var body: some View {
        List {
            Section {
                if let profile=store.profile { Label(profile.name,systemImage:"person.crop.circle") }
                DatePicker("Dal",selection:$start,displayedComponents:.date)
                DatePicker("Al",selection:$end,in:...Date(),displayedComponents:.date)
            } header: { Text("Periodo") }
            if valid && store.profile != nil {
                Section("Evacuazioni") {
                    LabeledContent("Totale",value:"\(count(.bowel))")
                    LabeledContent("Giorni con evacuazioni",value:"\(Set(stats.bowelEvents.map(\.day)).count)")
                    LabeledContent("Giorni dall'ultima al termine del periodo",value:stats.daysSinceLast.map{String($0)} ?? "—")
                    LabeledContent("Media giorni tra date registrate",value:stats.averageGap.map{String(format:"%.1f",$0)} ?? "—")
                }
                Section("Eventi nel periodo") {
                    let kinds = EventKind.allCases.filter { count($0) > 0 }
                    if kinds.isEmpty { Text("Nessuna registrazione.").foregroundStyle(.secondary) }
                    ForEach(kinds) { kind in
                        VStack(alignment:.leading,spacing:6) {
                            HStack {
                                Text(kind.emoji + " " + kind.title).font(.subheadline)
                                Spacer(); Text("\(count(kind))").font(.subheadline.bold()).monospacedDigit()
                            }
                            GeometryReader { geo in
                                ZStack(alignment:.leading) {
                                    Capsule().fill(Color.secondary.opacity(0.13))
                                    Capsule().fill(Color.accentColor).frame(width:geo.size.width * CGFloat(count(kind)) / CGFloat(max(1,kinds.map(count).max() ?? 1)))
                                }
                            }.frame(height:7).accessibilityHidden(true)
                        }.padding(.vertical,4)
                    }
                }
                Section {
                    Toggle("Includi note e dettagli",isOn:$includeNotes)
                    Button {
                        guard let profile = store.profile else { return }
                        report = ExportDocument(bytes:ReportPDF.make(profile:profile,events:range,from:startKey,to:endKey,includeNotes:includeNotes))
                        exporting=true
                    } label: { Label("Esporta report PDF",systemImage:"doc.richtext") }
                } header: { Text("Report per il pediatra") } footer: {
                    Text("Riepilogo delle registrazioni, non una valutazione clinica. Condividi il PDF soltanto con persone autorizzate.")
                }
            } else {
                Text(store.profile == nil ? "Crea un profilo nel Diario." : "La data iniziale deve precedere quella finale.").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Statistiche")
        .fileExporter(isPresented:$exporting,document:report,contentType:.pdf,defaultFilename:"DiarioBimbi-report") { result in
            if case .failure(let error) = result { store.errorMessage=error.localizedDescription }
        }
    }
}

enum ReportPDF {
    static func make(profile:ChildProfile,events:[DiaryEvent],from:String,to:String,includeNotes:Bool) -> Data {
        let bounds = CGRect(x:0,y:0,width:595,height:842)
        let renderer=UIGraphicsPDFRenderer(bounds:bounds)
        return renderer.pdfData { context in
            var y:CGFloat=0
            let left:CGFloat=44, width=bounds.width-88
            let color=UIColor(red:0.16,green:0.21,blue:0.19,alpha:1)
            func page() {
                context.beginPage(); y=40
                let attrs:[NSAttributedString.Key:Any]=[.font:UIFont.boldSystemFont(ofSize:18),.foregroundColor:color]
                ("Diario Bimbi" as NSString).draw(at:CGPoint(x:left,y:y),withAttributes:attrs)
                y += 36
            }
            func write(_ value:String,bold:Bool=false) {
                let font=bold ? UIFont.boldSystemFont(ofSize:12) : UIFont.systemFont(ofSize:11)
                let attrs:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:color]
                // Small chunks keep even very long annotations inside a page.
                for paragraph in value.components(separatedBy:.newlines) {
                    var rest=paragraph[...]
                    repeat {
                        let chunk=String(rest.prefix(220)); rest=rest.dropFirst(min(rest.count,220))
                        let ns=chunk as NSString
                        let height=ceil(ns.boundingRect(with:CGSize(width:width,height:10000),options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:attrs,context:nil).height)+4
                        if y+max(15,height)>790 { page() }
                        ns.draw(with:CGRect(x:left,y:y,width:width,height:max(15,height)),options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:attrs,context:nil)
                        y+=max(15,height)
                    } while !rest.isEmpty
                }
            }
            page()
            write("Profilo: \(profile.name)",bold:true)
            write("Periodo: \(from) – \(to)")
            let stats=DiaryStats(events:events,today:to)
            write("Totale evacuazioni: \(stats.count(.bowel,from:from,through:to))",bold:true)
            write("Tentativi falliti: \(stats.count(.attempt,from:from,through:to))")
            write("Riepilogo delle registrazioni inserite dai genitori; non costituisce una valutazione clinica.")
            y+=12
            write("Registro eventi",bold:true)
            for event in events.sorted(by:{ ($0.day,$0.time ?? "") < ($1.day,$1.time ?? "") }) {
                write("\(event.day)  \(event.time ?? "orario non indicato")  ·  \(event.kind.title) ×\(event.count)",bold:true)
                if event.legacy { write("Totale giornaliero importato.") }
                if includeNotes { for line in event.detailLines { write(line) } }
                y+=6
            }
            if events.isEmpty { write("Nessuna registrazione nel periodo.") }
            write("Documento privato: condividere soltanto con i destinatari autorizzati.")
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: DiaryStore
    @State private var editingProfile: ChildProfile?
    @State private var profileName=""
    @State private var showAdd=false
    @State private var exporting=false
    @State private var importing=false
    @State private var backup=ExportDocument(bytes:Data())
    @State private var pendingData: Data?
    @State private var pendingProfile: UUID?
    @State private var pendingSummary=""
    @State private var showConfirm=false
    @State private var showResult=false
    @State private var reminderTime=Date()
    @State private var schedulingReminder=false

    var body: some View {
        List {
            Section("Profili") {
                ForEach(store.data.profiles) { profile in
                    HStack {
                        Button { store.select(profile.id) } label: {
                            HStack { Text(profile.name).foregroundStyle(.primary); Spacer(); if profile.id == store.profile?.id { Image(systemName:"checkmark") } }
                        }.buttonStyle(.plain)
                        Button { editingProfile=profile; profileName=profile.name; showAdd=true } label: { Image(systemName:"pencil") }.buttonStyle(.borderless).accessibilityLabel("Rinomina profilo")
                    }
                }
                Button { editingProfile=nil; profileName=""; showAdd=true } label: { Label("Aggiungi profilo",systemImage:"plus.circle") }
            }
            Section("Famiglia") {
                NavigationLink { FamilySettingsView() } label: { Label("Condivisione familiare", systemImage: "person.2.fill") }
            }
            Section {
                Toggle("Mostra scala di Bristol",isOn:Binding(get:{store.data.showBristol},set:{ value in store.change{$0.showBristol=value} }))
            } header: { Text("Dettagli della cacca") } footer: { Text("Facoltativa: anche quando attiva puoi registrare senza indicare il tipo. I dati già inseriti rimangono salvati.") }
            Section {
                ForEach(EventKind.allCases) { kind in
                    Toggle(isOn:Binding(get:{store.data.enabledKinds.contains(kind)},set:{ value in
                        store.change { data in
                            if value { if !data.enabledKinds.contains(kind) { data.enabledKinds.append(kind) } }
                            else { data.enabledKinds.removeAll{$0 == kind} }
                            data.enabledKinds = EventKind.allCases.filter{ data.enabledKinds.contains($0) }
                        }
                    })) { Text(kind.emoji + " " + kind.title) }.disabled(kind == .bowel)
                }
            } header: { Text("Icone rapide") } footer: { Text("Le icone nascoste restano disponibili con il pulsante Tutte.") }
            Section {
                Toggle("Promemoria giornaliero",isOn:Binding(get:{store.data.reminderEnabled},set:{ value in
                    schedule(value)
                })).disabled(schedulingReminder)
                if store.data.reminderEnabled {
                    DatePicker("Orario",selection:$reminderTime,displayedComponents:.hourAndMinute)
                    Button("Aggiorna orario") { schedule(true) }.disabled(schedulingReminder)
                }
            } header: { Text("Promemoria") } footer: { Text("Notifica generica per ricordarti di aggiornare il diario, senza informazioni personali sulla schermata bloccata.") }
            Section {
                Button {
                    do { backup=ExportDocument(bytes:try store.backup()); exporting=true }
                    catch { store.errorMessage=error.localizedDescription }
                } label: { Label("Esporta backup JSON",systemImage:"square.and.arrow.up") }
                Button { importing=true } label: { Label("Importa diario / backup",systemImage:"square.and.arrow.down") }
                Text("I dati restano sul dispositivo salvo per i profili condivisi volontariamente tramite iCloud. Puoi esportare manualmente un backup. Il file contiene dati personali: conservalo in un luogo privato.").font(.caption).foregroundStyle(.secondary)
                Text("Per il vecchio DiarioCacca usa il suo file JSON (conteggi e note). Prima di confermare l'importazione vedrai il riepilogo. Crea e seleziona il profilo a cui appartengono i dati.").font(.caption).foregroundStyle(.secondary)
            } header: { Text("Backup e trasferimento") }
            Section("Informazioni") {
                LabeledContent("Versione",value:"1.1")
                Text("Nessuna pubblicità o tracker. iCloud facoltativo per la famiglia. Diario personale, non strumento diagnostico.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Impostazioni")
        .alert(editingProfile == nil ? "Nuovo profilo" : "Rinomina profilo",isPresented:$showAdd) {
            TextField("Nome o soprannome",text:$profileName)
            Button("Salva") {
                let name=profileName.trimmingCharacters(in:.whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                if let profile=editingProfile { store.change { data in if let i=data.profiles.firstIndex(where:{$0.id == profile.id}) { data.profiles[i].name=String(name.prefix(100)) } } }
                else { store.addProfile(name) }
            }
            Button("Annulla",role:.cancel) {}
        }
        .fileExporter(isPresented:$exporting,document:backup,contentType:.json,defaultFilename:"DiarioBimbi-backup") { result in
            if case .failure(let error)=result { store.errorMessage=error.localizedDescription }
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in
            do {
                let url=try result.get()
                let accessed=url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
                guard size <= 20*1024*1024 else { throw DiaryError.tooLarge }
                let bytes=try Data(contentsOf:url)
                pendingProfile=store.profile?.id
                let preview=try store.previewImport(bytes,profileID:pendingProfile)
                pendingData=bytes
                pendingSummary=preview.text
                showConfirm=true
            } catch { store.errorMessage=error.localizedDescription }
        }
        .confirmationDialog("Importa registrazioni",isPresented:$showConfirm,titleVisibility:.visible) {
            Button("Conferma importazione") {
                do {
                    if let bytes=pendingData { pendingSummary=try store.importData(bytes,profileID:pendingProfile).text; showResult=true }
                } catch { store.errorMessage=error.localizedDescription }
                pendingData=nil
            }
            Button("Annulla",role:.cancel) { pendingData=nil }
        } message: { Text(pendingSummary + "\nProfilo selezionato: " + (store.profile?.name ?? "nessuno") + ". I dati esistenti non saranno sovrascritti.") }
        .alert("Importazione completata",isPresented:$showResult) { Button("OK") {} } message: { Text(pendingSummary) }
        .onAppear {
            reminderTime=DayKey.calendar.date(bySettingHour:store.data.reminderHour,minute:store.data.reminderMinute,second:0,of:Date()) ?? Date()
        }
    }
    private func schedule(_ value:Bool) {
        schedulingReminder=true
        let components=Calendar.current.dateComponents([.hour,.minute],from:reminderTime)
        Task { await store.setReminder(enabled:value,hour:components.hour ?? 20,minute:components.minute ?? 0); schedulingReminder=false }
    }
}
