import SwiftUI
import Charts

extension Dashboard {
    var batteryState: String { s.charging ? "充电中" : s.plugged ? "外接电源":"电池供电" }
    @ViewBuilder var battery: some View {
        HStack {
            Stat("剩余电量",fmt(s.chargePct),batteryState,"battery.75percent",.green,trend(\.chargePct))
            Stat("电池端功率",powerText(s.watts),fmt(s.voltage," V",digits:2),"bolt",.blue,trend(\.watts),max:1)
            Stat("电池温度",temp(s.battery),fmt(s.current," A",digits:2),"thermometer.medium",.orange,trend(\.battery))
        }
        HStack(alignment:.top,spacing:14) {
            Block("电池健康") {
                Rows([("最大容量",model.health.map{"\($0)%"} ?? "—"),
                      ("容量损耗",model.health.map{"\(100-$0)%"} ?? "—"),
                      ("循环次数",s.cycles.map(String.init) ?? "—")])
            }
            Block("电源详情") {
                Rows([(s.charging ? "预计充满":"预计续航",s.remaining.map{"\($0/60) 小时 \($0%60) 分"} ?? "—"),
                      ("设计容量",s.design.map{"\($0) mAh"} ?? "—"),
                      ("当前满充估算",s.capacity.map{"\($0) mAh"} ?? "—")])
            }
        }
        Block("健康度历史") {
            if model.records.count > 1 {
                Chart(model.records) { r in
                    LineMark(x:.value("日期",r.id),y:.value("健康度",r.health)).foregroundStyle(.green).symbol(.circle)
                }.frame(height:130)
            }
            ForEach(model.records.reversed()) { r in
                HStack {
                    Text(r.id.formatted(date:.abbreviated,time:.omitted))
                    Spacer()
                    Text("健康度 \(r.health)%")
                    Spacer()
                    Text(r.cycles.map{"循环 \($0) 次"} ?? "—")
                    Spacer()
                    Text(r.capacity.map{"\($0) mAh"} ?? "—")
                }.monospacedDigit()
            }
        }
    }
    var storage: some View {
        let d = model.drive
        return Group {
            Block(d.name) {
                if let space = s.space, let free = s.free, space > 0 {
                    HStack {
                        Text("已用 " + fmt(space-free," GB",digits:1)).font(.title2.bold())
                        Spacer()
                        Text("可用 " + fmt(free," GB",digits:1) + "  /  " + fmt(space," GB",digits:1))
                    }
                    ProgressView(value:max(0,min(1,1-free/space))).tint(free/space < 0.1 ? .orange:.blue)
                } else { Text("无法读取数据卷容量") }
            }
            HStack {
                Stat("读取",rate(s.readRate),"设备累计 " + (s.totalDisk.map{amount($0.a)} ?? "—"),"arrow.down",.blue,trend(\.readRate),max:1)
                Stat("写入",rate(s.writeRate),"设备累计 " + (s.totalDisk.map{amount($0.b)} ?? "—"),"arrow.up",.teal,trend(\.writeRate),max:1)
            }
            Block("SSD 健康  ·  SMART") {
                Rows([("自检状态",d.status),("寿命用量",fmt(d.wear)),("介质错误",fmt(d.errors,"")),
                      ("控制器温度",temp(d.temperature)),("通电时间",fmt(d.hours," 小时")),("累计写入",fmt(d.written," TB",digits:2))])
            }
        }
    }
    @ViewBuilder var network: some View {
        HStack {
            Stat("下载",rate(s.download),"接口累计 " + (s.totalNet.map{amount($0.a)} ?? "—"),"arrow.down",.blue,trend(\.download),max:1)
            Stat("上传",rate(s.upload),"接口累计 " + (s.totalNet.map{amount($0.b)} ?? "—"),"arrow.up",.teal,trend(\.upload),max:1)
        }
        TrafficList(rows:model.traffic)
    }
    var settings: some View {
        Form {
            Section("监测") {
                Picker("刷新间隔",selection:$model.interval) {
                    ForEach([1,2,5,10],id:\.self) { Text("\($0) 秒").tag($0) }
                }.pickerStyle(.menu)
                Toggle("异常提醒",isOn:$model.alerts).toggleStyle(.switch)
                LabeledContent("CPU 温度阈值") {
                    Stepper("\(model.threshold)°C",value:$model.threshold,in:50...110,step:5)
                        .monospacedDigit().fixedSize()
                }.disabled(!model.alerts)
            }
            Section("提醒记录") {
                if model.incidents.isEmpty { Text("暂无提醒").foregroundStyle(.secondary) }
                ForEach(model.incidents) { event in
                    Button { review(event.sample) } label: {
                        HStack(spacing:14) {
                            Text(timeText(event.sample.date)).monospacedDigit().foregroundStyle(.secondary)
                            Text(event.title)
                            Spacer()
                            Image(systemName:"chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).help("回看")
                }
            }
        }.formStyle(.grouped)
    }

}

struct TrafficList: View {
    let rows: [Traffic]
    @State private var query = ""
    @State private var sort = 0
    func score(_ row:Traffic) -> Double {
        switch sort {
        case 0: return row.speed?.a ?? 0
        case 1: return row.speed?.b ?? 0
        default: return row.total.a + row.total.b
        }
    }
    var filtered: [Traffic] {
        rows.filter{query.isEmpty || $0.id.localizedCaseInsensitiveContains(query)}.sorted {
            score($0) == score($1) ? $0.id < $1.id : score($0) > score($1)
        }
    }
    var body: some View {
        Block("应用流量") {
            HStack {
                TextField("搜索进程或 PID",text:$query).textFieldStyle(.roundedBorder)
                Picker("排序",selection:$sort) {
                    Text("下载").tag(0)
                    Text("上传").tag(1)
                    Text("累计").tag(2)
                }.labelsHidden().pickerStyle(.segmented).frame(width:208)
            }
            line("进程.PID","下载","上传","已接收","已发送").foregroundStyle(.secondary)
            Divider()
            LazyVStack(spacing:12) {
                if filtered.isEmpty { Text(rows.isEmpty ? "等待网络统计或没有可用数据":"没有匹配进程") }
                ForEach(filtered) { r in
                    line(r.id,rate(r.speed?.a),rate(r.speed?.b),amount(r.total.a),amount(r.total.b))
                }
            }
        }
    }
    func line(_ name:String,_ a:String,_ b:String,_ c:String,_ d:String) -> some View {
        HStack {
            Text(name).frame(maxWidth:.infinity,alignment:.leading).truncationMode(.middle).help(name)
            Text(a).frame(width:106,alignment:.trailing)
            Text(b).frame(width:106,alignment:.trailing)
            Text(c).frame(width:96,alignment:.trailing)
            Text(d).frame(width:96,alignment:.trailing)
        }.lineLimit(1).monospacedDigit()
    }
}
