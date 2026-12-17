import SwiftUI
import Charts

enum Page: String, CaseIterable, Identifiable {
    case home = "Overview", history = "History", tasks = "Processes", cpu = "Processor", memory = "Memory", sensors = "Temperature", battery = "Battery", net = "Network", disk = "Storage", settings = "Settings"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .home: "square.grid.2x2"
        case .history: "clock.arrow.circlepath"
        case .tasks: "list.bullet.rectangle"
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .sensors: "thermometer.medium"
        case .battery: "battery.75percent"
        case .net: "arrow.up.arrow.down"
        case .disk: "internaldrive"
        case .settings: "gearshape"
        }
    }
}

struct Dashboard: View {
    @ObservedObject var model: Monitor
    var language: AppLanguage { model.language }
    @State var page = Page.home
    @State var pin: Sample?
    @Environment(\.openWindow) var open
    var s: Sample { model.current }
    var recent: ArraySlice<Sample> { model.history.suffix(60) }
    func trend(_ key: KeyPath<Sample,Double?>) -> [Double?] { recent.map { $0[keyPath:key] } }
    func review(_ sample: Sample?) { pin = sample; page = .history }
    var body: some View {
        NavigationSplitView {
            List(selection:$page) {
                ForEach([Page.home,.history,.tasks]) { row($0) }
                Section(language("Resources")) {
                    ForEach([Page.cpu,.memory,.sensors,.battery,.net,.disk]) { row($0) }
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min:154,ideal:178,max:235)
            .safeAreaInset(edge:.bottom) {
                Button { page = .settings } label: {
                    Label(language("Settings"),systemImage:"gearshape")
                        .frame(maxWidth:.infinity,alignment:.leading)
                        .padding(.vertical,7).padding(.horizontal,10)
                        .background(page == .settings ? Color.accentColor.opacity(0.14) : Color.clear,
                                    in:RoundedRectangle(cornerRadius:6))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).padding(10).keyboardShortcut(",",modifiers:.command)
            }
        } detail: {
            content
                .navigationTitle(language(page.rawValue))
                .toolbar {
                    ToolbarItemGroup(placement:.primaryAction) {
                        if !model.warning.isEmpty {
                            Button { page = .settings } label: {
                                Label(language.alert(model.warning),systemImage:"exclamationmark.triangle.fill").foregroundStyle(.orange)
                            }.help(language.alert(model.warning))
                        }
                        Button { model.toggle() } label: {
                            Label(model.paused ? language("Resume sampling"):language("Pause sampling"),systemImage:model.paused ? "play":"pause")
                        }.help(model.paused ? language("Resume sampling"):language("Pause sampling"))
                        Button { open(id:"mini") } label: {
                            Label(language("Mini Monitor"),systemImage:"macwindow.on.rectangle")
                        }.help(language("Open Mini Monitor"))
                    }
                }
                .frame(minWidth:748,minHeight:590)
        }
        .environment(\.appLanguage,language)
        .environment(\.locale,language.locale)
        .onChange(of:page) {
            model.showTraffic = page == .net
            if model.showTraffic { model.refreshTraffic() }
        }
        .onDisappear { model.showTraffic = false }
        .onAppear { model.showTraffic = page == .net }
    }

    func row(_ item:Page) -> some View {
        Label(language(item.rawValue),systemImage:item.icon).tag(item)
    }

    @ViewBuilder var content: some View {
        switch page {
        case .tasks: TaskList(rows:s.tasks).padding(18)
        case .settings: settings
        default:
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    switch page {
                    case .home: overview
                    case .cpu: processor
                    case .memory: memory
                    case .sensors: sensors
                    case .battery: battery
                    case .disk: storage
                    case .net: network
                    case .history: HistoryView(model:model,pin:$pin)
                    case .settings,.tasks: EmptyView()
                    }
                }.padding(20)
            }.id(page)
        }
    }
    func link<V:View>(_ target:Page,@ViewBuilder _ view:()->V) -> some View {
        Button { page = target } label: { view().contentShape(Rectangle()) }.buttonStyle(.plain).help(language("View ") + language(target.rawValue))
    }
    @ViewBuilder var overview: some View {
        HStack(spacing:14) {
            link(.cpu) { Stat(language("CPU Usage"),fmt(s.cpu,"%",digits:1),powerText(s.cpuWatts),"cpu",.blue,trend(\.cpu)) }
            link(.sensors) { Stat(language("CPU Temperature"),temp(s.processor),language("Thermal state · ") + language(s.thermal),"thermometer.medium",.orange,trend(\.processor)) }
            link(.cpu) { Stat(language("GPU Usage"),fmt(s.load),temp(s.gpu) + "  ·  " + powerText(s.gpuWatts),"square.stack.3d.up",.purple,trend(\.load)) }
        }
        HStack(spacing:14) {
            Block(language("Memory Breakdown")) {
                MemoryRing(s:s)
                Button(language("Memory pressure · ") + language(s.pressure)) { page = .memory }.buttonStyle(.link)
            }
            Block(language("Core Load")) {
                Cores(s:s)
                Button(chip + (language == .english ? "  ·  \(ProcessInfo.processInfo.processorCount) cores" : "  ·  \(ProcessInfo.processInfo.processorCount) 核")) { page = .cpu }.buttonStyle(.link)
            }
        }
        HStack(spacing:14) {
            link(.battery) { Stat(language("Battery"),fmt(s.chargePct),batteryState + "  ·  " + powerText(s.watts),"battery.75percent",.green) }
            link(.net) { Stat(language("Download"),rate(s.download),"↑ " + rate(s.upload),"network",.teal) }
            link(.disk) { Stat(language("Free Space"),fmt(s.free," GB",digits:1),language("Writing ") + rate(s.writeRate),"internaldrive",.indigo) }
        }
        Block(language("Top Processes")) {
            TopRows(rows:model.history.last?.tasks ?? [])
            HStack {
                Spacer()
                Button(language("All Processes")) { page = .tasks }
                Button(language("View peak temperature")) { review(model.history.filter{$0.processor != nil}.max{ ($0.processor ?? 0) < ($1.processor ?? 0) }) }
            }.buttonStyle(.link)
        }
    }
    @ViewBuilder var processor: some View {
        HStack {
            Stat(language("Efficiency Cores"),fmt(s.power[4]," MHz"),"","leaf",.teal)
            Stat(language("Performance Cores"),fmt(s.power[5]," MHz"),"","bolt",.blue)
            Stat("GPU",fmt(s.power[6]," MHz"),"","square.stack.3d.up",.purple)
        }
        Block(language("Logical cores  ·  ") + fmt(s.cpu)) { Cores(s:s) }
        HStack {
            Stat(language("CPU Power"),powerText(s.cpuWatts),temp(s.processor),"cpu",.blue,trend(\.cpuWatts),max:1)
            Stat(language("GPU Power"),powerText(s.gpuWatts),temp(s.gpu),"square.stack.3d.up",.purple,trend(\.gpuWatts),max:1)
        }
        Block(language("Other Components")) {
            Rows([(language("Neural Engine"),powerText(s.power[2])),(language("Unified Memory"),powerText(s.power[3]))])
        }
    }
    @ViewBuilder var memory: some View {
        HStack(spacing:24) {
            MemoryRing(s:s)
            Divider()
            VStack(spacing:14) {
                HStack {
                    Text(language("Memory Pressure")).font(.headline)
                    Spacer()
                    Circle().fill(pressureColor).frame(width:8,height:8)
                    Text(language(s.pressure))
                }
                Divider()
                Rows([(language("Physical Memory"),gb(ram)),(language("Used"),gb(s.memory)),(language("Swap"),gb(s.swap))])
            }
        }.panel(22)
        HStack(spacing:16) {
            Stat(language("Memory Usage"),fmt(s.percent),"","memorychip",.blue,trend(\.percent))
            Stat(language("Swap"),gb(s.swap),"","arrow.left.arrow.right",.orange,trend(\.swap),max:1)
        }
        Block(language("Top Memory Users")) {
            TopRows(rows:Array(s.tasks.sorted{$0.mb > $1.mb}.prefix(8)),byMemory:true)
        }
    }
    var pressureColor: Color {
        switch s.pressure {
        case "Normal": .green
        case "Elevated": .orange
        case "Critical": .red
        default: .secondary
        }
    }
    @ViewBuilder var sensors: some View {
        HStack {
            Stat(language("CPU Average"),temp(s.processor),language("Thermal state: ") + language(s.thermal),"thermometer.medium",.orange,trend(\.processor))
            Stat(language("GPU Average"),temp(s.gpu),"","square.stack.3d.up",.purple,trend(\.gpu))
            Stat(language("Battery"),temp(s.battery),batteryState,"battery.75percent",.green,trend(\.battery))
        }
        Block(language("Sensors")) {
            ForEach(["Tp","Te","Tg"],id:\.self) { prefix in
                Text(["Tp":language("Performance Cluster"),"Te":language("Efficiency Cluster"),"Tg":language("GPU")][prefix]!).font(.headline)
                LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4),spacing:10) {
                    ForEach(s.sensors.keys.filter{$0.hasPrefix(prefix)}.sorted(),id:\.self) { key in
                        HStack { Text(key).foregroundStyle(.secondary); Spacer(); Text(temp(s.sensors[key])).monospacedDigit() }
                            .padding(12).background(.quaternary.opacity(0.55),in:RoundedRectangle(cornerRadius:9))
                    }
                }
            }
            Button(language("View history")) { review(nil) }.buttonStyle(.link)
        }
    }
}
