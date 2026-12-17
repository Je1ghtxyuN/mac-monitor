import SwiftUI
import Charts
import UniformTypeIdentifiers

enum Track: String, CaseIterable {
    case heat = "Temperature", cpu = "CPU", gpu = "GPU", memory = "Memory", power = "Power", down = "Download", write = "Write"
    func value(_ s: Sample) -> Double? {
        switch self {
        case .heat: s.processor
        case .cpu: s.cpu
        case .gpu: s.load
        case .memory: s.percent
        case .power: s.cpuWatts
        case .down: s.download.map{$0/1e6}
        case .write: s.writeRate.map{$0/1e6}
        }
    }
    var unit: String {
        switch self {
        case .heat: "°C"
        case .power: " W"
        case .down,.write: " MB/s"
        default: "%"
        }
    }
}

struct HistoryView: View {
    @ObservedObject var model: Monitor
    @ObservedObject var live: LiveFeed
    var language: AppLanguage { model.language }
    @Binding var pin: Sample?
    @State private var track = Track.heat
    @State private var minutes = 60
    @State private var exportError = false
    var points: [Sample] {
        let start = model.current.date.addingTimeInterval(-Double(minutes)*60)
        return model.history.filter { $0.date >= start }
    }
    var body: some View {
        let data = points
        let selected = pin ?? model.current
        let tracks = Track.allCases.filter { metric in
            metric == .cpu || metric.value(selected) != nil || data.reversed().contains { metric.value($0) != nil }
        }
        let peak = data.filter{track.value($0) != nil}.max{(track.value($0) ?? 0) < (track.value($1) ?? 0)}
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Menu {
                    Picker(language("Metric"),selection:$track) {
                        ForEach(tracks,id:\.self) { Text(language($0.rawValue)).tag($0) }
                    }
                } label: {
                    HStack(spacing:6) {
                        Text(language(track.rawValue)).font(.headline)
                        Image(systemName:"chevron.down").font(.caption.bold()).foregroundStyle(.secondary)
                    }
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                Spacer()
                Picker(language("Range"),selection:$minutes) {
                    ForEach([2,15,60],id:\.self) { Text(language == .english ? "\($0) min" : "\($0) 分钟").tag($0) }
                }.labelsHidden().pickerStyle(.segmented).frame(width:222)
            }
            HStack(alignment:.firstTextBaseline,spacing:10) {
                Text(fmt(track.value(selected),track.unit,digits:1))
                    .font(.system(size:30,weight:.medium)).monospacedDigit()
                if pin != nil {
                    Text(timeText(selected.date)).monospacedDigit().foregroundStyle(.secondary)
                    Button { pin = nil } label: {
                        Label(language("Return to live"),systemImage:"xmark.circle.fill").labelStyle(.iconOnly)
                    }.buttonStyle(.plain).foregroundStyle(.secondary).help(language("Return to live"))
                }
                Spacer()
                Button { pin = peak } label: {
                    Label(language("Peak ") + fmt(peak.flatMap(track.value),track.unit,digits:1),systemImage:"chart.line.uptrend.xyaxis")
                        .foregroundStyle(.secondary).monospacedDigit()
                }.buttonStyle(.plain).disabled(peak == nil).help(language("Go to peak"))
            }
            chart(data,selected)
        }.panel()
            .onAppear { if !tracks.contains(track) { track = .cpu } }
            .onChange(of:tracks) { available in if !available.contains(track) { track = .cpu } }
            .onChange(of:minutes) { _ in pin = nil }
            .toolbar {
                ToolbarItem(placement:.primaryAction) {
                    Button { export(data) } label: {
                        Label(language("Export CSV"),systemImage:"square.and.arrow.up")
                    }.disabled(data.isEmpty).help(language("Export CSV"))
                }
            }
            .alert(language("Couldn’t export. Check the save location."),isPresented:$exportError) {}
        HStack {
            Stat("CPU",fmt(selected.cpu),temp(selected.processor),"cpu",.blue)
            if selected.load != nil || selected.gpu != nil {
                Stat("GPU",fmt(selected.load),temp(selected.gpu),"square.stack.3d.up",.purple)
            }
            Stat(language("Memory"),fmt(selected.percent),language("Pressure: ") + language(selected.pressure),"memorychip",.orange)
        }
        Block(language("Top processes  ·  ") + timeText(selected.date)) {
            TopRows(rows:Array(selected.tasks.sorted{$0.cpu > $1.cpu}.prefix(5)))
        }
    }
    func chart(_ data:[Sample],_ selected:Sample) -> some View {
        let selectable = Binding<Date?>(get:{pin?.date},set:{ date in
            guard let date else { return }
            pin = data.min{abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))}
        })
        let color: Color = track == .heat ? .orange : .blue
        return Chart {
            ForEach(data) { point in
                if let value = track.value(point) {
                    AreaMark(x:.value(language("Time"),point.date),y:.value(language(track.rawValue),value))
                        .foregroundStyle(LinearGradient(colors:[color.opacity(0.17),.clear],startPoint:.top,endPoint:.bottom))
                    LineMark(x:.value(language("Time"),point.date),y:.value(language(track.rawValue),value))
                        .foregroundStyle(color).lineStyle(StrokeStyle(lineWidth:1.8,lineJoin:.round))
                }
            }
            if let start = data.first?.date, selected.date >= start, let v = track.value(selected) {
                RuleMark(x:.value(language("Selected"),selected.date)).foregroundStyle(.secondary.opacity(0.4))
                PointMark(x:.value(language("Time"),selected.date),y:.value(language(track.rawValue),v)).foregroundStyle(color)
            }
        }
        .chartXAxis { AxisMarks(values:.automatic(desiredCount:5)) { AxisValueLabel() } }
        .chartYAxis { AxisMarks(values:.automatic(desiredCount:4)) { AxisGridLine(); AxisValueLabel() } }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance:0).onChanged { drag in
                        let origin = geometry[proxy.plotAreaFrame].minX
                        selectable.wrappedValue = proxy.value(atX:drag.location.x-origin,as:Date.self)
                    })
            }
        }.frame(height:190)
    }
    func export(_ points:[Sample]) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "MacMonitor.csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let iso = ISO8601DateFormatter()
        var csv = "time,cpu_pct,cpu_c,gpu_pct,gpu_c,memory_gib,swap_gib,cpu_w,gpu_w,battery_pct,down_Bps,up_Bps,read_Bps,write_Bps,top_pid\n"
        for p in points {
            let values: [Double?] = [p.cpu,p.processor,p.load,p.gpu,p.memory,p.swap,p.cpuWatts,p.gpuWatts,p.chargePct,p.download,p.upload,p.readRate,p.writeRate]
            let numbers = values.map { $0.map{String($0)} ?? "" }
            csv += ([iso.string(from:p.date)] + numbers + [p.tasks.first.map{String($0.id)} ?? ""]).joined(separator:",") + "\n"
        }
        do { try csv.write(to:url,atomically:true,encoding:.utf8) } catch { exportError = true }
    }
}
