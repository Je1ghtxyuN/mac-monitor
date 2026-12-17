import Foundation

func selfCheck() -> Never {
    let first = Sample.read()
    Thread.sleep(forTimeInterval:1)
    let s = Sample.read(after:first)
    let d = Drive.read(), health = batteryHealth(), traffic = Traffic.read()
    print(chip,ram,"GiB",s.cores.count,"cores",s.tasks.count,"processes",s.sensors.count,"sensors")
    print("Memory",s.parts,s.swap as Any,s.pressure,"GPU",s.load as Any)
    print("Power & clocks",s.power.compactMap{$0})
    print("Battery",health as Any,s.watts as Any,s.remaining as Any)
    print("Drive",d,s.space as Any,s.free as Any,s.disk as Any)
    print("Network",s.network as Any,traffic.count,"rows")
    let model = Monitor()
    var hot = s
    hot.processor = 150
    model.consume(hot)
    model.consume(hot)
    let bounds = s.cores.allSatisfy { (0...100).contains($0) } && (s.memory ?? 1000) <= ram
    let reset = Pair(a:2,b:1).rate(from:Pair(a:3,b:1),seconds:1) == nil
    let fixture = "en0 1500 <Link#1> address 1 0 5000000000 1 0 9000000000 0\nen0 1500 IP address 1 0 5000000000 1 0 9000000000 0"
    let network = interfaceTotals(Data(fixture.utf8))
    print("Interface totals",s.totalNet as Any)
    let checks = [
        "CPU":s.cores.count == 10 && bounds && s.tasks.count > 0,
        "内存":s.parts.count == 3 && s.swap != nil && s.pressure != "—",
        "传感器":s.sensors.count >= 20 && s.gpu != nil && s.processor != nil && s.battery != nil,
        "电池":health != nil && s.watts != nil && s.cycles != nil,
        "功耗与频率":s.power.prefix(6).allSatisfy{$0 != nil} && s.load != nil,
        "磁盘":s.disk != nil && d.status != "—" && s.free != nil,
        "流量":!traffic.isEmpty && s.network != nil && reset && network?.a == 5e9 && network?.b == 9e9,
        "历史与提醒":model.history.last?.tasks.count == 5 && model.incidents.count == (model.alerts ? 1 : 0)
    ]
    print(checks)
    exit(checks.values.contains(false) ? 1 : 0)
}
