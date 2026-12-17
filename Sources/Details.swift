import SwiftUI
import Charts

extension Dashboard {
    var batteryState: String { s.charging ? language("Charging") : s.plugged ? language("Plugged in"):language("On battery") }
    @ViewBuilder var battery: some View {
        HStack {
            Stat(language("Charge"),fmt(s.chargePct),batteryState,"battery.75percent",.green,trend(\.chargePct))
            Stat(language("Battery Power"),powerText(s.watts),fmt(s.voltage," V",digits:2),"bolt",.blue,trend(\.watts),max:1)
            Stat(language("Battery Temperature"),temp(s.battery),fmt(s.current," A",digits:2),"thermometer.medium",.orange,trend(\.battery))
        }
        HStack(alignment:.top,spacing:14) {
            Block(language("Battery Health")) {
                Rows([(language("Maximum capacity"),model.health.map{"\($0)%"} ?? "—"),
                      (language("Wear"),model.health.map{"\(100-$0)%"} ?? "—"),
                      (language("Cycle count"),s.cycles.map(String.init) ?? "—")])
            }
            Block(language("Power Details")) {
                Rows([(s.charging ? language("Time to full"):language("Time remaining"),s.remaining.map{language == .english ? "\($0/60) h \($0%60) min" : "\($0/60) 小时 \($0%60) 分"} ?? "—"),
                      (language("Design capacity"),s.design.map{"\($0) mAh"} ?? "—"),
                      (language("Full charge capacity"),s.capacity.map{"\($0) mAh"} ?? "—")])
            }
        }
        Block(language("Health History")) {
            if model.records.count > 1 {
                Chart(model.records) { r in
                    LineMark(x:.value(language("Date"),r.id),y:.value(language("Health"),r.health)).foregroundStyle(.green).symbol(.circle)
                }.frame(height:130)
            }
            ForEach(model.records.reversed()) { r in
                HStack {
                    Text(r.id,format:.dateTime.year().month().day())
                    Spacer()
                    Text(language("Health") + " \(r.health)%")
                    Spacer()
                    Text(r.cycles.map{language == .english ? "Cycles: \($0)" : "循环 \($0) 次"} ?? "—")
                    Spacer()
                    Text(r.capacity.map{"\($0) mAh"} ?? "—")
                }.monospacedDigit()
            }
        }
    }
    var storage: some View {
        let d = model.drive
        return Group {
            Block(language(d.name)) {
                if let space = s.space, let free = s.free, space > 0 {
                    HStack {
                        Text(language("Used: ") + fmt(space-free," GB",digits:1)).font(.title2.bold())
                        Spacer()
                        Text(language("Available: ") + fmt(free," GB",digits:1) + "  /  " + fmt(space," GB",digits:1))
                    }
                    ProgressView(value:max(0,min(1,1-free/space))).tint(free/space < 0.1 ? .orange:.blue)
                } else { Text(language("Volume capacity unavailable")) }
            }
            HStack {
                Stat(language("Read"),rate(s.readRate),language("Device total: ") + (s.totalDisk.map{amount($0.a)} ?? "—"),"arrow.down",.blue,trend(\.readRate),max:1)
                Stat(language("Write"),rate(s.writeRate),language("Device total: ") + (s.totalDisk.map{amount($0.b)} ?? "—"),"arrow.up",.teal,trend(\.writeRate),max:1)
            }
            if d.status != "—" { Block(language("SSD Health  ·  SMART")) {
                Rows([(language("Status"),language(d.status)),(language("Life used"),fmt(d.wear)),(language("Media errors"),fmt(d.errors,"")),
                      (language("Controller temperature"),temp(d.temperature)),(language("Power-on hours"),fmt(d.hours,language(" h"))),(language("Lifetime writes"),fmt(d.written," TB",digits:2))])
            } }
        }
    }
    @ViewBuilder var network: some View {
        HStack {
            Stat(language("Download"),rate(s.download),language("Interface total: ") + (s.totalNet.map{amount($0.a)} ?? "—"),"arrow.down",.blue,trend(\.download),max:1)
            Stat(language("Upload"),rate(s.upload),language("Interface total: ") + (s.totalNet.map{amount($0.b)} ?? "—"),"arrow.up",.teal,trend(\.upload),max:1)
        }
        TrafficList(rows:model.traffic)
    }
    var settings: some View {
        Form {
            Section(language("General")) {
                Picker(language("Language"), selection:$model.language) {
                    Text("English").tag(AppLanguage.english)
                    Text("简体中文").tag(AppLanguage.chinese)
                }.pickerStyle(.menu)
            }
            Section(language("Monitoring")) {
                Picker(language("Sampling mode"),selection:$model.profile) {
                    ForEach(Profile.allCases,id:\.self) { Text(language($0.rawValue)).tag($0) }
                }.pickerStyle(.menu)
                Picker(language("Refresh interval"),selection:$model.interval) {
                    ForEach([1,2,5,10],id:\.self) { Text(language == .english ? "\($0) s" : "\($0) 秒").tag($0) }
                }.pickerStyle(.menu)
                Toggle(language("Alerts"),isOn:$model.alerts).toggleStyle(.switch)
                if s.processor != nil {
                    LabeledContent(language("CPU temperature threshold")) {
                        Stepper("\(model.threshold)°C",value:$model.threshold,in:50...110,step:5)
                            .monospacedDigit().fixedSize()
                    }.disabled(!model.alerts)
                }
            }
            Section(language("Alert History")) {
                if model.incidents.isEmpty { Text(language("No alerts")).foregroundStyle(.secondary) }
                ForEach(model.incidents) { event in
                    Button { review(event.sample) } label: {
                        HStack(spacing:14) {
                            Text(timeText(event.sample.date)).monospacedDigit().foregroundStyle(.secondary)
                            Text(language.alert(event.title))
                            Spacer()
                            Image(systemName:"chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).help(language("Review"))
                }
            }
        }.formStyle(.grouped)
    }

}

struct TrafficList: View {
    @Environment(\.appLanguage) private var language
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
        Block(language("App Traffic")) {
            HStack {
                TextField(language("Search by process or PID"),text:$query).textFieldStyle(.roundedBorder)
                Picker(language("Sort"),selection:$sort) {
                    Text(language("Download")).tag(0)
                    Text(language("Upload")).tag(1)
                    Text(language("Total")).tag(2)
                }.labelsHidden().pickerStyle(.segmented).frame(width:260)
            }
            line(language("Process.PID"),language("Download"),language("Upload"),language("Received"),language("Sent")).foregroundStyle(.secondary)
            Divider()
            LazyVStack(spacing:12) {
                if filtered.isEmpty { Text(rows.isEmpty ? language("Waiting for network data"):language("No matching processes")) }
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
