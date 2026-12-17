import SwiftUI
import Charts
import UniformTypeIdentifiers

enum Track: String, CaseIterable {
    case heat = "温度", cpu = "CPU", gpu = "GPU", memory = "内存", power = "功耗", down = "下载", write = "写入"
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
        let peak = data.filter{track.value($0) != nil}.max{(track.value($0) ?? 0) < (track.value($1) ?? 0)}
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Menu {
                    Picker("指标",selection:$track) {
                        ForEach(Track.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    HStack(spacing:6) {
                        Text(track.rawValue).font(.headline)
                        Image(systemName:"chevron.down").font(.caption.bold()).foregroundStyle(.secondary)
                    }
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                Spacer()
                Picker("范围",selection:$minutes) {
                    ForEach([2,15,60],id:\.self) { Text("\($0) 分钟").tag($0) }
                }.labelsHidden().pickerStyle(.segmented).frame(width:222)
            }
            HStack(alignment:.firstTextBaseline,spacing:10) {
                Text(fmt(track.value(selected),track.unit,digits:1))
                    .font(.system(size:30,weight:.medium)).monospacedDigit()
                if pin != nil {
                    Text(timeText(selected.date)).monospacedDigit().foregroundStyle(.secondary)
                    Button { pin = nil } label: {
                        Label("回到实时",systemImage:"xmark.circle.fill").labelStyle(.iconOnly)
                    }.buttonStyle(.plain).foregroundStyle(.secondary).help("回到实时")
                }
                Spacer()
                Button { pin = peak } label: {
                    Label("峰值 " + fmt(peak.flatMap(track.value),track.unit,digits:1),systemImage:"chart.line.uptrend.xyaxis")
                        .foregroundStyle(.secondary).monospacedDigit()
                }.buttonStyle(.plain).disabled(peak == nil).help("定位峰值")
            }
            chart(data,selected)
        }.panel().onChange(of:minutes) { pin = nil }
            .toolbar {
                ToolbarItem(placement:.secondaryAction) {
                    Button { export(data) } label: {
                        Label("导出 CSV",systemImage:"square.and.arrow.up")
                    }.disabled(data.isEmpty).help("导出 CSV")
                }
            }
            .alert("导出失败，请检查保存位置。",isPresented:$exportError) {}
        HStack {
            Stat("CPU",fmt(selected.cpu),temp(selected.processor),"cpu",.blue)
            Stat("GPU",fmt(selected.load),temp(selected.gpu),"square.stack.3d.up",.purple)
            Stat("内存",fmt(selected.percent),"压力 " + selected.pressure,"memorychip",.orange)
        }
        Block("活跃进程  ·  " + timeText(selected.date)) {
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
                    AreaMark(x:.value("时间",point.date),y:.value(track.rawValue,value))
                        .foregroundStyle(LinearGradient(colors:[color.opacity(0.17),.clear],startPoint:.top,endPoint:.bottom))
                    LineMark(x:.value("时间",point.date),y:.value(track.rawValue,value))
                        .foregroundStyle(color).lineStyle(StrokeStyle(lineWidth:1.8,lineJoin:.round))
                }
            }
            if let start = data.first?.date, selected.date >= start, let v = track.value(selected) {
                RuleMark(x:.value("选中",selected.date)).foregroundStyle(.secondary.opacity(0.4))
                PointMark(x:.value("时间",selected.date),y:.value(track.rawValue,v)).foregroundStyle(color)
            }
        }
        .chartXAxis { AxisMarks(values:.automatic(desiredCount:5)) { AxisValueLabel() } }
        .chartYAxis { AxisMarks(values:.automatic(desiredCount:4)) { AxisGridLine(); AxisValueLabel() } }
        .chartXSelection(value:selectable).frame(height:190)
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
