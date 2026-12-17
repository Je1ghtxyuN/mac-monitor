import SwiftUI
import Charts

enum Page: String, CaseIterable, Identifiable {
    case home = "总览", history = "历史", tasks = "进程", cpu = "处理器", memory = "内存", sensors = "温度", battery = "电池", net = "网络", disk = "存储", settings = "设置"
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
                Section("资源") {
                    ForEach([Page.cpu,.memory,.sensors,.battery,.net,.disk]) { row($0) }
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min:154,ideal:178,max:235)
            .safeAreaInset(edge:.bottom) {
                Button { page = .settings } label: {
                    Label("设置",systemImage:"gearshape")
                        .frame(maxWidth:.infinity,alignment:.leading)
                        .padding(.vertical,7).padding(.horizontal,10)
                        .background(page == .settings ? Color.accentColor.opacity(0.14) : Color.clear,
                                    in:RoundedRectangle(cornerRadius:6))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).padding(10).keyboardShortcut(",",modifiers:.command)
            }
        } detail: {
            content
                .navigationTitle(page.rawValue)
                .toolbar {
                    ToolbarItemGroup(placement:.primaryAction) {
                        if !model.warning.isEmpty {
                            Button { page = .settings } label: {
                                Label(model.warning,systemImage:"exclamationmark.triangle.fill").foregroundStyle(.orange)
                            }.help(model.warning)
                        }
                        Button { model.toggle() } label: {
                            Label(model.paused ? "继续采样":"暂停采样",systemImage:model.paused ? "play":"pause")
                        }.help(model.paused ? "继续采样":"暂停采样")
                        Button { open(id:"mini") } label: {
                            Label("悬浮窗",systemImage:"macwindow.on.rectangle")
                        }.help("打开悬浮窗")
                    }
                }
                .frame(minWidth:748,minHeight:590)
        }
        .onChange(of:page) {
            model.showTraffic = page == .net
            if model.showTraffic { model.refreshTraffic() }
        }
        .onDisappear { model.showTraffic = false }
        .onAppear { model.showTraffic = page == .net }
    }

    func row(_ item:Page) -> some View {
        Label(item.rawValue,systemImage:item.icon).tag(item)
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
        Button { page = target } label: { view().contentShape(Rectangle()) }.buttonStyle(.plain).help("查看" + target.rawValue)
    }
    @ViewBuilder var overview: some View {
        HStack(spacing:14) {
            link(.cpu) { Stat("CPU 使用率",fmt(s.cpu,"%",digits:1),powerText(s.cpuWatts),"cpu",.blue,trend(\.cpu)) }
            link(.sensors) { Stat("CPU 温度",temp(s.processor),"热压力 · " + s.thermal,"thermometer.medium",.orange,trend(\.processor)) }
            link(.cpu) { Stat("GPU 使用率",fmt(s.load),temp(s.gpu) + "  ·  " + powerText(s.gpuWatts),"square.stack.3d.up",.purple,trend(\.load)) }
        }
        HStack(spacing:14) {
            Block("内存构成") {
                MemoryRing(s:s)
                Button("内存压力 · " + s.pressure) { page = .memory }.buttonStyle(.link)
            }
            Block("核心负载") {
                Cores(s:s)
                Button(chip + "  ·  \(s.cores.count) 核") { page = .cpu }.buttonStyle(.link)
            }
        }
        HStack(spacing:14) {
            link(.battery) { Stat("电池",fmt(s.chargePct),batteryState + "  ·  " + powerText(s.watts),"battery.75percent",.green) }
            link(.net) { Stat("下载",rate(s.download),"↑ " + rate(s.upload),"network",.teal) }
            link(.disk) { Stat("可用空间",fmt(s.free," GB",digits:1),"写入 " + rate(s.writeRate),"internaldrive",.indigo) }
        }
        Block("活跃进程") {
            TopRows(rows:model.history.last?.tasks ?? [])
            HStack {
                Spacer()
                Button("全部进程") { page = .tasks }
                Button("回看温度峰值") { review(model.history.filter{$0.processor != nil}.max{ ($0.processor ?? 0) < ($1.processor ?? 0) }) }
            }.buttonStyle(.link)
        }
    }
    @ViewBuilder var processor: some View {
        HStack {
            Stat("能效核",fmt(s.power[4]," MHz"),"","leaf",.teal)
            Stat("性能核",fmt(s.power[5]," MHz"),"","bolt",.blue)
            Stat("GPU",fmt(s.power[6]," MHz"),"","square.stack.3d.up",.purple)
        }
        Block("逻辑核心  ·  " + fmt(s.cpu)) { Cores(s:s) }
        HStack {
            Stat("CPU 功耗",powerText(s.cpuWatts),temp(s.processor),"cpu",.blue,trend(\.cpuWatts),max:1)
            Stat("GPU 功耗",powerText(s.gpuWatts),temp(s.gpu),"square.stack.3d.up",.purple,trend(\.gpuWatts),max:1)
        }
        Block("其他组件") {
            Rows([("神经网络引擎 ANE",powerText(s.power[2])),("统一内存 DRAM",powerText(s.power[3]))])
        }
    }
    @ViewBuilder var memory: some View {
        HStack(spacing:24) {
            MemoryRing(s:s)
            Divider()
            VStack(spacing:14) {
                HStack {
                    Text("内存压力").font(.headline)
                    Spacer()
                    Circle().fill(pressureColor).frame(width:8,height:8)
                    Text(s.pressure)
                }
                Divider()
                Rows([("物理内存",gb(ram)),("已用",gb(s.memory)),("交换空间",gb(s.swap))])
            }
        }.panel(22)
        HStack(spacing:16) {
            Stat("内存使用率",fmt(s.percent),"","memorychip",.blue,trend(\.percent))
            Stat("交换空间",gb(s.swap),"","arrow.left.arrow.right",.orange,trend(\.swap),max:1)
        }
        Block("内存占用") {
            TopRows(rows:Array(s.tasks.sorted{$0.mb > $1.mb}.prefix(8)),byMemory:true)
        }
    }
    var pressureColor: Color {
        switch s.pressure {
        case "正常": .green
        case "偏高": .orange
        case "紧张": .red
        default: .secondary
        }
    }
    @ViewBuilder var sensors: some View {
        HStack {
            Stat("CPU 平均",temp(s.processor),"热压力 " + s.thermal,"thermometer.medium",.orange,trend(\.processor))
            Stat("GPU 平均",temp(s.gpu),"","square.stack.3d.up",.purple,trend(\.gpu))
            Stat("电池",temp(s.battery),batteryState,"battery.75percent",.green,trend(\.battery))
        }
        Block("传感器读数") {
            ForEach(["Tp","Te","Tg"],id:\.self) { prefix in
                Text(["Tp":"性能核区域","Te":"能效核区域","Tg":"GPU 区域"][prefix]!).font(.headline)
                LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4),spacing:10) {
                    ForEach(s.sensors.keys.filter{$0.hasPrefix(prefix)}.sorted(),id:\.self) { key in
                        HStack { Text(key).foregroundStyle(.secondary); Spacer(); Text(temp(s.sensors[key])).monospacedDigit() }
                            .padding(12).background(.quaternary.opacity(0.55),in:RoundedRectangle(cornerRadius:9))
                    }
                }
            }
            Button("查看历史") { review(nil) }.buttonStyle(.link)
        }
    }
}
