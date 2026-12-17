import Foundation

func selfCheck() -> Never {
    let first = Sample.read()
    Thread.sleep(forTimeInterval:1)
    let s = Sample.read(after:first)
    let d = Drive.read()
    let health = Device.hasBattery ? batteryHealth() : nil
    print(chip,ram,"GiB",Device.labels,s.tasks.count,"processes")
    print("Temperatures",s.sensors.count,"CPU",s.processor as Any,"GPU",s.gpu as Any,"fans",s.fans)
    print("Memory",s.parts,s.swap as Any,s.pressure,"GPU load",s.load as Any)
    print("Power & clocks",s.power.map{$0.map{String(format:"%.2f",$0)} ?? "-"})
    print("Battery present",Device.hasBattery,health as Any,s.watts as Any,s.charge as Any)
    print("Drive",Device.diskID as Any,d,s.space as Any,s.free as Any,s.disk as Any)
    print("Network",s.totalNet as Any,s.network as Any,Traffic.read().count,"rows")
    let checks = [
        "CPU":s.cores.count == ProcessInfo.processInfo.processorCount && s.cores.allSatisfy{ (0...100).contains($0) },
        "Processes":!s.tasks.isEmpty && s.tasks.allSatisfy{$0.cpu.isFinite && $0.cpu >= 0},
        "Memory":s.parts.count == 3 && (s.memory ?? -1) >= 0 && (s.memory ?? 0) <= ram,
        "Storage":s.space != nil && s.free != nil,
        "Sensors in range":s.sensors.values.allSatisfy{$0.isFinite && $0>0 && $0<130},
        "Power in range":s.power.compactMap{$0}.allSatisfy{$0.isFinite && $0>=0}
    ]
    print("Core checks (optional channels reported above):",checks)
    exit(checks.values.contains(false) ? 1 : 0)
}
