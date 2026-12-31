import SwiftUI
import UIKit

private let accent = Color(red:0.21,green:0.44,blue:0.36)

struct DiaryView: View {
    @EnvironmentObject var store: DiaryStore
    @State private var selected = Date()
    @State private var month = DayKey.monthStart(Date())
    @State private var edit: DiaryEvent?
    @State private var delete: DiaryEvent?
    @State private var addingProfile = false
    @State private var name = ""
    @State private var showAll = false
    private var day: String { DayKey.make(selected) }
    private var selectedEvents: [DiaryEvent] {
        store.events.filter { $0.day == day }.sorted { ($0.time ?? "") > ($1.time ?? "") }
    }
    private var monthEvents: [DiaryEvent] {
        store.events.filter { $0.day.hasPrefix(String(DayKey.make(month).prefix(7))) }
    }
    private var stats: DiaryStats { DiaryStats(events:store.events,today:DayKey.make(Date())) }
    private var selectedIsFuture: Bool { day > DayKey.make(Date()) }

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                profileHeader
                if store.blocked {
                    Text("Diario in sola lettura. Non cancellare l'app.").foregroundStyle(.red)
                }
                if store.profile != nil {
                    summary
                    calendarCard
                    quickActions
                    dayEvents
                } else {
                    VStack(spacing:16) {
                        Image(systemName:"person.crop.circle.badge.plus").font(.system(size:48)).foregroundStyle(accent)
                        Text("Il tuo diario, ogni giorno").font(.title2.bold())
                        Text("Crea un profilo per iniziare. Puoi usare un soprannome e aggiungere altri profili in seguito.").foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button("Crea profilo") { addingProfile = true }.buttonStyle(.borderedProminent)
                    }.frame(maxWidth:.infinity).padding(28).cardStyle()
                }
            }.padding()
        }
        .background(Color(uiColor:.systemGroupedBackground))
        .navigationTitle("Diario Bimbi")
        .toolbar { ToolbarItem(placement:.topBarTrailing) { Button("Oggi") { selected=Date(); month=DayKey.monthStart(selected) } } }
        .sheet(item:$edit) { EventEditor(event:$0) }
        .alert("Nuovo profilo",isPresented:$addingProfile) {
            TextField("Nome o soprannome",text:$name)
            Button("Crea") { store.addProfile(name); name="" }
            Button("Annulla",role:.cancel) { name="" }
        }
        .confirmationDialog("Eliminare questa registrazione?",isPresented:Binding(get:{delete != nil},set:{if !$0 { delete=nil }}),titleVisibility:.visible) {
            Button("Elimina",role:.destructive) { if let delete { store.remove(delete) }; delete=nil }
            Button("Annulla",role:.cancel) { delete=nil }
        }
    }
    private var profileHeader: some View {
        HStack {
            Image(systemName:"person.crop.circle.fill").font(.system(size:33)).foregroundStyle(accent)
            VStack(alignment:.leading,spacing:2) {
                Text(store.profile?.name ?? "Nessun profilo").font(.title3.bold())
                if let id = store.profile?.id, store.data.links.contains(where: { $0.profileID == id }) {
                    Label("Diario familiare", systemImage: "person.2.fill").font(.caption).foregroundStyle(.secondary)
                } else { Text("Diario personale").font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            Menu {
                ForEach(store.data.profiles) { p in
                    Button { store.select(p.id) } label: {
                        if p.id == store.profile?.id { Label(p.name,systemImage:"checkmark") } else { Text(p.name) }
                    }
                }
                Button { addingProfile=true } label: { Label("Aggiungi profilo",systemImage:"plus") }
            } label: { Image(systemName:"chevron.up.chevron.down").padding(12).background(accent.opacity(0.10),in:Circle()) }
            .accessibilityLabel("Cambia profilo")
        }
    }
    private var summary: some View {
        HStack(spacing:12) {
            VStack(alignment:.leading,spacing:6) {
                Text("Ultima cacca").font(.caption).foregroundStyle(.secondary)
                Text(stats.daysSinceLast.map { $0 == 0 ? "Oggi" : "\($0) g" } ?? "—").font(.system(.title,design:.rounded).bold())
                Text(stats.lastDay.flatMap(DayKey.date).map { $0.formatted(.dateTime.day().month(.abbreviated).year()) } ?? "Nessun dato").font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth:.infinity,alignment:.leading).padding(16).cardStyle()
            VStack(alignment:.leading,spacing:6) {
                Text("Cacche nel mese").font(.caption).foregroundStyle(.secondary)
                Text("\(monthEvents.filter{$0.kind == .bowel}.reduce(0){$0+$1.count})").font(.system(.title,design:.rounded).bold())
                Text(month.formatted(.dateTime.month(.wide)).capitalized).font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth:.infinity,alignment:.leading).padding(16).cardStyle()
        }
    }
    private var calendarCard: some View {
        VStack(spacing:12) {
            HStack {
                Button { shift(-1) } label: { Image(systemName:"chevron.left").font(.headline).frame(width:44,height:44) }.accessibilityLabel("Mese precedente")
                Spacer()
                Text(month.formatted(.dateTime.month(.wide).year()).capitalized).font(.headline)
                Spacer()
                Button { shift(1) } label: { Image(systemName:"chevron.right").font(.headline).frame(width:44,height:44) }.accessibilityLabel("Mese successivo")
            }
            let columns = Array(repeating:GridItem(.flexible(minimum:0),spacing:3),count:7)
            LazyVGrid(columns:columns,spacing:4) {
                ForEach(Array(["Lun","Mar","Mer","Gio","Ven","Sab","Dom"].enumerated()),id:\.offset) { _, value in
                    Text(value).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }
                ForEach(DayKey.calendarDays(month),id:\.self) { date in cell(date) }
            }
        }.padding(12).cardStyle()
    }
    private func cell(_ date: Date) -> some View {
        let key = DayKey.make(date)
        let entries = store.events.filter { $0.day == key }
        let kinds = EventKind.allCases.filter { kind in entries.contains { $0.kind == kind } }
        let active = key == day
        let inside = DayKey.calendar.component(.month,from:date) == DayKey.calendar.component(.month,from:month)
        let isToday = key == DayKey.make(Date())
        return Button {
            selected=date
            if !inside { month=DayKey.monthStart(date) }
        } label: {
            VStack(spacing:3) {
                Text("\(DayKey.calendar.component(.day,from:date))").font(.subheadline.weight(active ? .bold : .medium))
                HStack(spacing:0) {
                    ForEach(Array(kinds.prefix(2))) { Text($0.emoji).font(.system(size:13)) }
                    if kinds.count > 2 { Text("+").font(.system(size:9,weight:.bold)) }
                }.frame(height:15)
                let n = entries.filter{$0.kind == .bowel}.reduce(0){$0+$1.count}
                if n>1 { Text("×\(n)").font(.system(size:9,weight:.semibold)) } else { Text(" ").font(.system(size:9)) }
            }
            .frame(maxWidth:.infinity,minHeight:56)
            .foregroundStyle(active ? Color.white : Color.primary)
            .background(active ? accent : isToday ? accent.opacity(0.13) : Color.clear,in:RoundedRectangle(cornerRadius:10))
            .opacity(inside ? 1 : 0.4)
        }.buttonStyle(.plain)
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month(.wide)) + ", \(entries.count) registrazioni")
        .accessibilityAddTraits(active ? .isSelected : [])
    }
    private func shift(_ direction:Int) {
        if let m = DayKey.calendar.date(byAdding:.month,value:direction,to:month) {
            month=m
            selected = DayKey.calendar.isDate(Date(),equalTo:m,toGranularity:.month) ? Date() : m
        }
    }
    private var quickActions: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                VStack(alignment:.leading,spacing:3) {
                    Text("Registra evento").font(.headline)
                    Text(selected.formatted(.dateTime.weekday(.wide).day().month(.wide)).capitalized).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(showAll ? "Preferiti" : "Tutte") { showAll.toggle() }.font(.subheadline)
            }
            if selectedIsFuture {
                Text("Scegli oggi o una data passata.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:8),count:3),spacing:8) {
                    ForEach(showAll ? EventKind.allCases : store.data.enabledKinds) { kind in
                        Button {
                            if kind == .note, let profile = store.profile {
                                edit = DiaryEvent(profileID:profile.id,day:day,time:DayKey.calendar.isDateInToday(selected) ? DayKey.time(Date()) : nil,kind:kind)
                            } else if store.quickAdd(kind,day:selected) {
                                UIImpactFeedbackGenerator(style:.soft).impactOccurred()
                            }
                        } label: {
                            VStack(spacing:5) {
                                Text(kind.emoji).font(.system(size:29))
                                Text(kind.title).font(.caption.weight(.medium)).multilineTextAlignment(.center).lineLimit(2)
                            }.padding(8).frame(maxWidth:.infinity,minHeight:82).background(accent.opacity(0.07),in:RoundedRectangle(cornerRadius:13))
                        }.buttonStyle(.plain)
                        .accessibilityHint("Registra un evento. Puoi aggiungere dettagli dopo.")
                    }
                }
                Text("Un tocco per registrare. Tocca l'evento sotto per aggiungere dettagli.").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(16).cardStyle()
    }
    private var dayEvents: some View {
        VStack(alignment:.leading,spacing:9) {
            HStack {
                Text("Registrazioni").font(.headline)
                Spacer()
                Text("\(selectedEvents.count)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            if selectedEvents.isEmpty {
                Text("Nessuna registrazione per questo giorno.").font(.subheadline).foregroundStyle(.secondary).padding(.vertical,8)
            }
            ForEach(selectedEvents) { event in
                Divider()
                HStack(spacing:10) {
                    Text(event.kind.emoji).font(.title2).accessibilityHidden(true)
                    Button { edit=event } label: {
                        VStack(alignment:.leading,spacing:3) {
                            Text(event.kind.title + (event.count>1 ? " ×\(event.count)" : "")).font(.subheadline.weight(.semibold))
                            Text(event.time ?? (event.legacy ? "Importata · orario non registrato" : "Orario non indicato")).font(.caption).foregroundStyle(.secondary)
                            if let author = event.registeredBy { Text("Da: " + author).font(.caption2).foregroundStyle(.secondary) }
                            if !event.note.isEmpty { Text(event.note).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                        }.frame(maxWidth:.infinity,alignment:.leading)
                    }.buttonStyle(.plain)
                    Button { edit=event } label: { Image(systemName:"pencil").frame(width:36,height:38) }.accessibilityLabel("Modifica \(event.kind.title)")
                    Button { delete=event } label: { Image(systemName:"trash").foregroundStyle(.secondary).frame(width:36,height:38) }.accessibilityLabel("Elimina \(event.kind.title)")
                }
            }
        }.padding(16).cardStyle()
    }
}

extension View {
    func cardStyle() -> some View { background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:20)) }
}

struct EventEditor: View {
    @EnvironmentObject var store: DiaryStore
    @Environment(\.dismiss) var dismiss
    @State var event: DiaryEvent
    let original: DiaryEvent
    @State private var existed = false
    @State private var details = false
    @State private var hasTime = false
    @State private var clock = Date()
    private let bristolLabels = ["Palline dure separate","Allungata e grumosa","Allungata con crepe","Morbida e liscia","Pezzi morbidi","Pastosa","Liquida"]
    init(event: DiaryEvent) { original = event; _event = State(initialValue:event) }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack { Text(event.kind.emoji).font(.largeTitle); Text(event.kind.title).font(.headline) }
                    Stepper("Numero: \(event.count)",value:$event.count,in:1...10000)
                    Toggle("Indica orario",isOn:$hasTime)
                    if hasTime { DatePicker("Orario",selection:$clock,displayedComponents:.hourAndMinute) }
                    if event.legacy { Text("Dato importato: la registrazione originale era un totale giornaliero.").font(.caption).foregroundStyle(.secondary) }
                }
                Section("Note facoltative") { TextField("Scrivi una nota",text:$event.note,axis:.vertical).lineLimit(3...8) }
                if event.kind == .bowel {
                    Section {
                        DisclosureGroup("Dettagli facoltativi",isExpanded:$details) {
                            Picker("Quantità",selection:$event.quantity) {
                                Text("Non indicata").tag(String?.none)
                                ForEach(["Poca","Normale","Abbondante"],id:\.self) { Text($0).tag(Optional($0)) }
                            }
                            Picker("Difficoltà / dolore",selection:$event.difficulty) {
                                Text("Non indicata").tag(String?.none)
                                ForEach(["Nessuna","Lieve","Moderata","Forte"],id:\.self) { Text($0).tag(Optional($0)) }
                            }
                            Picker("Evacuazione",selection:$event.assistance) {
                                Text("Non indicata").tag(String?.none)
                                ForEach(["Spontanea","Con aiuto"],id:\.self) { Text($0).tag(Optional($0)) }
                            }
                            if store.data.showBristol || event.bristol != nil {
                                Picker("Scala di Bristol",selection:$event.bristol) {
                                    Text("Non indicata").tag(Int?.none)
                                    ForEach(1...7,id:\.self) { n in Text("Tipo \(n) · \(bristolLabels[n-1])").tag(Optional(n)) }
                                }
                            } else {
                                Text("La scala di Bristol si può attivare nelle Impostazioni.").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    } header: { Text("Consistenza e modalità") } footer: { Text("Puoi lasciare tutti i dettagli vuoti.") }
                }
            }
            .navigationTitle("Registrazione")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("Salva") {
                        event.time = hasTime ? DayKey.time(clock) : nil
                        let current = store.data.events.first(where: { $0.id == original.id })
                        guard existed ? current == original : current == nil else {
                            store.errorMessage = "Questa registrazione è cambiata. Chiudi e riaprila prima di modificarla."; return
                        }
                        if store.update(event) { dismiss() }
                    }.disabled(event.kind == .note && event.note.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                existed = store.data.events.contains(where: { $0.id == original.id })
                details = event.bristol != nil || event.quantity != nil || event.difficulty != nil || event.assistance != nil
                hasTime = event.time != nil
                if let time=event.time {
                    let p=time.split(separator:":").compactMap{Int($0)}
                    if p.count == 2 { clock=DayKey.calendar.date(bySettingHour:p[0],minute:p[1],second:0,of:Date()) ?? Date() }
                }
            }
        }
    }
}
