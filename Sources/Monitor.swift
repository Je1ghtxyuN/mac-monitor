import SwiftUI
import Combine
import IOKit

struct TaskRow: Identifiable {
    let id: Int
    let name: String
    let cpu, mb: Double

    init(id:Int,name:String,cpu:Double,mb:Double) {
        self.id=id; self.name=name; self.cpu=cpu; self.mb=mb
    }

    init?(_ line: Substring) {
        let f = line.split(maxSplits: 3, whereSeparator: \.isWhitespace)
        guard f.count == 4, let pid = Int(f[0]), let usage = Double(f[1]), let kb = Double(f[2]) else { return nil }
        id = pid
        name = (String(f[3]) as NSString).lastPathComponent
        cpu = usage
        mb = kb / 1024
    }
}

func output(_ path: String, _ args: [String]) -> Data {
    let process = Process(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = args
    process.environment = ["LC_ALL":"C","PATH":"/usr/bin:/bin:/usr/sbin:/sbin"]
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return Data() }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return data
}

func batteryHealth() -> Int? {
    let data = output("/usr/sbin/system_profiler", ["SPPowerDataType","-json"])
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String:[[String:Any]]],
          let info = json["SPPowerDataType"]?.compactMap({$0["sppower_battery_health_info"] as? [String:Any]}).first,
          let value = info["sppower_battery_health_maximum_capacity"] as? String else { return nil }
    return Int(value.filter(\.isNumber))
}

func chipName() -> String {
    var b = [CChar](repeating: 0, count: 128), size = b.count
    return sysctlbyname("machdep.cpu.brand_string", &b, &size, nil, 0) == 0 ? String(cString:b) : "Mac"
}
let chip = chipName()
let gib = 1073741824.0
let ram = Double(ProcessInfo.processInfo.physicalMemory) / gib

struct Pair {
    let a, b: Double
    func rate(from other: Pair?, seconds: Double) -> Pair? {
        guard let other, seconds > 0, a >= other.a, b >= other.b else { return nil }
        return Pair(a:(a-other.a)/seconds,b:(b-other.b)/seconds)
    }
}

// NET_RT_IFLIST2 returns truncated counters on this Mac. netstat exposes
// the full byte counts. Only count link rows, never the repeated IP rows.
func interfaceTotals(_ data: Data) -> Pair? {
    var inbound = 0.0, outbound = 0.0, found = false
    for line in String(decoding:data,as:UTF8.self).split(separator:"\n") {
        let f = line.split(whereSeparator: \.isWhitespace)
        guard f.count >= 11, f[0].hasPrefix("en"), f[2].hasPrefix("<Link"),
              let a = Double(f[f.count-5]), let b = Double(f[f.count-2]) else { continue }
        found = true
        inbound += a
        outbound += b
    }
    return found ? Pair(a:inbound,b:outbound) : nil
}

struct Drive {
    var name = "Internal Drive", status = "—"
    var wear, hours, errors, temperature, written: Double?
    static func read() -> Drive {
        var d = Drive()
        guard let id = Device.diskID else { return d }
        let data = output("/usr/sbin/diskutil", ["info","-plist",id])
        guard let json = try? PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any],
              json["Internal"] as? Bool == true else { return d }
        d.name = json["MediaName"] as? String ?? d.name
        d.status = json["SMARTStatus"] as? String ?? "—"
        if let stats = json["SMARTDeviceSpecificKeysMayVaryNotGuaranteed"] as? [String:NSNumber] {
            d.wear = stats["PERCENTAGE_USED"]?.doubleValue
            d.hours = stats["POWER_ON_HOURS_0"]?.doubleValue
            d.errors = stats["MEDIA_ERRORS_0"]?.doubleValue
            d.temperature = stats["TEMPERATURE"].map { $0.doubleValue - 273.15 }
            d.written = stats["DATA_UNITS_WRITTEN_0"].map { $0.doubleValue * 512000 / 1e12 }
        }
        return d
    }
}

func registry(_ type: String, _ key: String) -> [String:NSNumber]? {
    let service = IOServiceGetMatchingService(0, IOServiceMatching(type))
    guard service != 0 else { return nil }
    defer { IOObjectRelease(service) }
    return IORegistryEntryCreateCFProperty(service,key as CFString,nil,0)?.takeRetainedValue() as? [String:NSNumber]
}

struct Sample: Identifiable {
    var date = Date()
    var id: Date { date }
    var uptime = ProcessInfo.processInfo.systemUptime
    var cores = [Double]()
    var cpu: Double? { cores.isEmpty ? nil : cores.reduce(0,+) / Double(cores.count) }
    var parts = [Double]()
    var memory: Double? { parts.isEmpty ? nil : parts.reduce(0,+) }
    var percent: Double? { memory.map { $0 / ram * 100 } }
    var pressure = "—", thermal = "—"
    var sensors = [String:Double]()
    var fans = [String:Double]()
    var batteryStamp = -Double.infinity
    static private let processes = Processes()
    var swap, processor, gpu, battery, load, voltage, current: Double?
    var watts: Double? { guard let current, let voltage else { return nil }; return abs(current * voltage) }
    var charge, cycles, remaining, design, capacity: Int?
    var plugged = false, charging = false
    var tasks = [TaskRow]()
    var network, disk, totalNet, totalDisk: Pair?
    var space, free: Double?
    var power = [Double?](repeating:nil,count:7)
    var cpuWatts: Double? { power[0] }
    var gpuWatts: Double? { power[1] }
    var chargePct: Double? { charge.map(Double.init) }
    var download: Double? { network?.a }
    var upload: Double? { network?.b }
    var readRate: Double? { disk?.a }
    var writeRate: Double? { disk?.b }

    static func read(after previous: Sample? = nil, interval: Double = 2, cadence:Double = 0, background:Bool = false) -> Sample {
        var s = Sample()
        let dt = s.uptime - (previous?.uptime ?? s.uptime)
        let continuous = dt > 0 && s.date.timeIntervalSince(previous?.date ?? s.date) < interval * 3 + 1
        var loads = [Double](repeating:0,count:128)
        let n = Int(readLoads(&loads,128))
        if continuous { s.cores = Array(loads.prefix(n)) }
        var mem = [Double](repeating:-1,count:5)
        memoryStats(&mem)
        if mem[0] >= 0 { s.parts = mem.prefix(3).map{$0/gib} }
        if mem[3] >= 0 { s.swap = mem[3]/gib }
        s.pressure = [1:"Normal",2:"Elevated",4:"Critical"][Int(mem[4])] ?? "—"
        var raw = [Double](repeating:-1,count:7)
        measure(&raw,dt)
        if continuous { s.power = raw.map { $0 >= 0 ? $0 : nil } }
        s.load = registry("IOAccelerator","PerformanceStatistics")?["Device Utilization %"]?.doubleValue
        var bytes = [UInt64](repeating:0,count:2)
        if interfaceBytes(&bytes) > 0 {
            s.totalNet = Pair(a:Double(bytes[0]),b:Double(bytes[1]))
        } else {
            s.totalNet = interfaceTotals(output("/usr/sbin/netstat",["-ibn"]))
        }
        s.totalDisk = Device.diskTotals()
        if continuous {
            s.network = s.totalNet?.rate(from:previous?.totalNet,seconds:dt)
            s.disk = s.totalDisk?.rate(from:previous?.totalDisk,seconds:dt)
        }
        if let fs = try? FileManager.default.attributesOfFileSystem(forPath:NSHomeDirectory()) {
            s.space = (fs[.systemSize] as? NSNumber).map{$0.doubleValue/1e9}
            s.free = (fs[.systemFreeSize] as? NSNumber).map{$0.doubleValue/1e9}
        }
        ProbeSet.current.read(&s)
        if Device.hasBattery {
            if let old = previous, s.uptime-old.batteryStamp < 9.85 {
                s.batteryStamp=old.batteryStamp
                s.charge=old.charge; s.cycles=old.cycles; s.plugged=old.plugged
                s.charging=old.charging; s.voltage=old.voltage; s.current=old.current
                s.design=old.design; s.capacity=old.capacity; s.remaining=old.remaining
                s.battery=old.battery
            } else {
                s.readBattery()
            }
            s.sensors["TB0T"] = s.battery
        }
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: s.thermal = "Normal"
        case .fair: s.thermal = "Fair"
        case .serious: s.thermal = "Serious"
        case .critical: s.thermal = "Critical"
        @unknown default: break
        }
        s.tasks = processes.read(now:s.uptime,cadence:cadence,background:background,force:!continuous)
        return s
    }

    private mutating func readBattery() {
        batteryStamp = uptime
        let temperature = Double(sensor("TB0T"))
        if temperature>0 && temperature<130 { battery=temperature }
        let service = IOServiceGetMatchingService(0, IOServiceMatching("AppleSmartBattery"))
        if service != 0 {
            defer { IOObjectRelease(service) }
            func number(_ name: String) -> NSNumber? {
                IORegistryEntryCreateCFProperty(service,name as CFString,nil,0)?.takeRetainedValue() as? NSNumber
            }
            self.cycles = number("CycleCount")?.intValue
            if let value = number("CurrentCapacity")?.doubleValue,
               let maxCharge = number("MaxCapacity")?.doubleValue, maxCharge > 0 {
                charge = Int(min(100,max(0,100*value/maxCharge)).rounded())
            }
            self.plugged = number("ExternalConnected")?.boolValue ?? false
            self.charging = number("IsCharging")?.boolValue ?? false
            self.voltage = number("Voltage").map { $0.doubleValue/1000 }
            self.current = number("InstantAmperage").map { Double($0.int32Value)/1000 }
            self.design = number("DesignCapacity")?.intValue
            self.capacity = number("AppleRawMaxCapacity")?.intValue
            if let minutes = number(self.charging ? "AvgTimeToFull" : "AvgTimeToEmpty")?.intValue,
               minutes > 0, minutes < 65535, self.charging || !self.plugged { self.remaining = minutes }
            if self.battery == nil, let raw = number("VirtualTemperature") { self.battery = raw.doubleValue / 100 }
        }
    }
}

struct Traffic: Identifiable {
    let id: String
    let total: Pair
    var speed: Pair?
    static func read() -> [Traffic] {
        let data = output("/usr/bin/nettop",["-P","-L","1","-x","-n","-J","bytes_in,bytes_out"])
        return String(decoding:data,as:UTF8.self).split(separator:"\n").compactMap { line in
            let fields = line.split(separator:",")
            guard fields.count >= 3, let a = Double(fields[fields.count-2]), let b = Double(fields.last!) else { return nil }
            return Traffic(id:fields.dropLast(2).joined(separator:","),total:Pair(a:a,b:b))
        }
    }
}

struct Record: Codable, Identifiable {
    var id: Date
    var health: Int
    var cycles: Int?
    var capacity: Int?
}

struct Incident: Identifiable {
    let id = UUID()
    let title: String
    let sample: Sample
}

// Keep the menu bar live without invalidating a hidden dashboard.
final class MenuReading: ObservableObject {
    @Published private(set) var value: Double?
    @Published private(set) var temperature = false
    func update(_ sample: Sample) {
        let degrees = sample.processor != nil
        let next = (sample.processor ?? sample.cpu)?.rounded()
        if temperature != degrees { temperature = degrees }
        if value != next { value = next }
    }
}

// Only the metric views need to refresh on every tick.
final class LiveFeed: ObservableObject {
    let objectWillChange = ObservableObjectPublisher()
}

final class Monitor: ObservableObject {
    @Published var language = AppLanguage.saved() {
        didSet { UserDefaults.standard.set(language.rawValue, forKey:"language") }
    }
    let menu = MenuReading()
    let live = LiveFeed()
    private(set) var current = Sample()
    @Published var health: Int?
    @Published var drive = Drive()
    @Published var paused = false
    @Published var traffic = [Traffic]()
    @Published var incidents = [Incident]()
    @Published var warning = ""
    @Published var records = [Record]()
    @Published var profile = Profile(rawValue:UserDefaults.standard.string(forKey:"profile") ?? "") ?? .balanced {
        didSet {
            UserDefaults.standard.set(profile.rawValue,forKey:"profile")
            interval = profile.normalInterval
        }
    }
    @Published var interval = UserDefaults.standard.integer(forKey:"interval").nonzero ?? 2 {
        didSet { UserDefaults.standard.set(interval,forKey:"interval"); schedule() }
    }
    @Published var threshold = UserDefaults.standard.integer(forKey:"limit").nonzero ?? 90 {
        didSet { UserDefaults.standard.set(threshold,forKey:"limit") }
    }
    @Published var alerts = UserDefaults.standard.object(forKey:"alerts") as? Bool ?? true {
        didSet { UserDefaults.standard.set(alerts,forKey:"alerts"); if !alerts { warning = "" } }
    }
    private(set) var history = History()
    private let queue = DispatchQueue(label:"local.macmonitor",qos:.utility)
    private var busy = false, trafficBusy = false
    private var timer: Timer?
    private(set) var background = false
    private var observers = [NSObjectProtocol]()
    var step:Int { profile.step(interval,background:background) }
    private var checked = Date.distantPast, trafficDate = Date.distantPast
    var showTraffic = false
    private var previous: Sample?
    private var generation = 0
    private var previousStep = 0

    init() {
        if let data = UserDefaults.standard.data(forKey:"batteryDays"),
           let rows = try? JSONDecoder().decode([Record].self,from:data) { records = rows }
    }
    func start() {
        guard observers.isEmpty else { return }
        for event in [NSWindow.didChangeOcclusionStateNotification,NSApplication.didHideNotification,
                      NSApplication.didUnhideNotification,NSWindow.willCloseNotification,NSWindow.didMiniaturizeNotification,
                      NSWindow.didDeminiaturizeNotification] {
            observers.append(NotificationCenter.default.addObserver(forName:event,object:nil,queue:.main) { [weak self] _ in
                DispatchQueue.main.async { self?.updateVisibility() }
            })
        }
        schedule()
        tick()
        DispatchQueue.main.async { self.updateVisibility() }
    }
    private func updateVisibility() {
        let hidden = NSApp.isHidden || !NSApp.windows.contains {
            $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible) && $0.canBecomeKey
        }
        guard hidden != background else { return }
        background = hidden
        schedule()
        if !hidden { live.objectWillChange.send(); tick() }
    }
    private func schedule() {
        timer?.invalidate()
        guard !paused else { return }
        let t = Timer(timeInterval:Double(step),repeats:true) { [weak self] _ in self?.tick() }
        t.tolerance = Double(step) * 0.1
        RunLoop.main.add(t,forMode:.common)
        timer = t
    }
    func toggle() {
        paused.toggle()
        schedule()
        generation += 1
        previous = nil
        trafficDate = .distantPast
        if !paused { tick() }
    }
    func refreshTraffic() {
        guard showTraffic, !background, !paused, !trafficBusy else { return }
        trafficBusy = true
        let token = generation
        DispatchQueue.global(qos:.utility).async {
            let rows = Traffic.read()
            let now = Date()
            DispatchQueue.main.async {
                self.trafficBusy = false
                guard token == self.generation, self.showTraffic else { return }
                let seconds = now.timeIntervalSince(self.trafficDate)
                let old = Dictionary(self.traffic.map { ($0.id,$0.total) },uniquingKeysWith:{a,_ in a})
                self.traffic = rows.map { item in
                    var row = item
                    if seconds < 20 { row.speed = row.total.rate(from:old[row.id],seconds:seconds) }
                    return row
                }
                self.trafficDate = now
            }
        }
    }
    func tick() {
        guard !paused, !busy else { return }
        if showTraffic && Date().timeIntervalSince(trafficDate) > 2.5 { refreshTraffic() }
        busy = true
        let check = Date().timeIntervalSince(checked) > 1800
        let prior = previous, period = Double(max(step,previousStep)), token = generation
        previousStep = step
        let cadence = profile.processInterval, hidden = background
        if check { checked = Date() }
        queue.async {
            let sample = Sample.read(after:prior,interval:period,cadence:cadence,background:hidden)
            DispatchQueue.main.async {
                self.busy = false
                guard token == self.generation else { return }
                self.consume(sample)
            }
            if check {
                let capacity = Device.hasBattery ? batteryHealth() : nil, disk = Drive.read()
                DispatchQueue.main.async {
                    self.checked = Date()
                    self.drive = disk
                    self.health = capacity
                    if let capacity {
                        let day = Calendar.current.startOfDay(for:sample.date)
                        let record = Record(id:day,health:capacity,cycles:sample.cycles,capacity:sample.capacity)
                        self.records.removeAll { $0.id == day }
                        self.records.append(record)
                        UserDefaults.standard.set(try? JSONEncoder().encode(self.records),forKey:"batteryDays")
                    }
                }
            }
        }
    }
    func consume(_ sample: Sample) {
        var point = sample
        // History uses aggregate temperatures only. Keep per-probe data live.
        point.sensors = [:]
        point.fans = [:]
        point.tasks = []
        for row in sample.tasks {
            if point.tasks.count == 5 && row.cpu <= point.tasks[4].cpu { continue }
            let index = point.tasks.firstIndex { $0.cpu < row.cpu } ?? point.tasks.count
            point.tasks.insert(row,at:index)
            if point.tasks.count>5 { point.tasks.removeLast() }
        }
        history.append(point)
        previous = point
        if !background { live.objectWillChange.send() }
        current = sample
        menu.update(sample)
        var flags = [String]()
        if (sample.processor ?? 0) >= Double(threshold) { flags.append("CPU ≥ \(threshold)°C") }
        if sample.pressure == "Critical" { flags.append("Critical memory pressure") }
        if ["Serious","Critical"].contains(sample.thermal) { flags.append(sample.thermal + " thermal state") }
        if !sample.plugged && (sample.charge ?? 100) <= 15 { flags.append("Low battery") }
        if (sample.free ?? 100) < 10 { flags.append("Less than 10 GB free") }
        let title = alerts ? flags.joined(separator:" · ") : ""
        if warning != title {
            warning = title
            if !title.isEmpty {
                incidents.insert(Incident(title:title,sample:point),at:0)
                incidents = Array(incidents.prefix(100))
            }
        }
    }
}

private extension Int { var nonzero: Int? { self == 0 ? nil : self } }
