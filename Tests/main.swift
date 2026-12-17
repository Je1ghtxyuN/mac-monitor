import Foundation

var passed = 0
func expect(_ condition: @autoclosure () -> Bool, _ description: String) {
    guard condition() else { fatalError("Failed: \(description)") }
    passed += 1
}

let fixture = """
en0 1500 <Link#1> address 1 0 5000000000 1 0 9000000000 0
en0 1500 IP address 1 0 5000000000 1 0 9000000000 0
en1 1500 <Link#2> address 1 0 10 1 0 30 0
lo0 16384 <Link#3> address 1 0 1 1 0 1 0
"""
let total = interfaceTotals(Data(fixture.utf8))
expect(total?.a == 5e9+10 && total?.b == 9e9+30, "64-bit link totals without duplicate IP or loopback")
expect(interfaceTotals(Data()) == nil, "no network data")
let start = Pair(a:20,b:10)
let end = Pair(a:40,b:40)
expect(end.rate(from:start,seconds:2)?.a == 10, "rate")
expect(start.rate(from:end,seconds:1) == nil, "reset")
expect(end.rate(from:start,seconds:0) == nil, "zero interval")
let row = TaskRow("  42 127.2 2048 /Applications/Example App")
expect(row?.name == "Example App" && row?.mb == 2 && row?.cpu == 127.2, "spaces and multicore CPU")
expect(TaskRow("bad data") == nil, "malformed process line")
let model = Monitor()
var point = Sample()
point.cores = [25,75]
point.parts = [1,2,3]
point.tasks = (1...8).compactMap { TaskRow(Substring("\($0) \($0) 100 Example")) }
point.processor = 120
expect(point.cpu == 50 && point.memory == 6, "sample aggregates")
model.consume(point)
point.date.addTimeInterval(1)
model.consume(point)
expect(model.history.last?.tasks.map(\.id) == [8,7,6,5,4], "top five")
expect(model.incidents.count == (model.alerts ? 1 : 0), "deduplicate alerts")
point.date.addTimeInterval(3601)
point.processor = 30
model.consume(point)
expect(model.history.count == 1 && model.warning.isEmpty, "expire history and clear warning")
let suite = "MacMonitor.Tests." + UUID().uuidString
let preferences = UserDefaults(suiteName:suite)!
expect(AppLanguage.saved(in:preferences) == .english, "English on first launch")
preferences.set("zh-Hans",forKey:"language")
expect(AppLanguage.saved(in:preferences)("Settings") == "设置", "restore Chinese")
preferences.set("unsupported",forKey:"language")
expect(AppLanguage.saved(in:preferences) == .english, "unsupported language fallback")
preferences.removePersistentDomain(forName:suite)
let alert = "Low battery · Critical thermal state"
expect(AppLanguage.chinese.alert(alert) == "低电量 · 热压力严重", "translate stored events")
expect(AppLanguage.english.alert(alert) == alert, "English alert")
expect(Device.coreLabels([0:"P",1:"E",2:"P",3:"M"],count:4) == ["P1","E1","P2","M1"], "use actual topology")
expect(Device.coreLabels([:],count:2) == ["#1","#2"], "generic core labels")
let apfs:[String:Any] = ["APFSPhysicalStores":[["APFSPhysicalStore":"disk12s3"]],"ParentWholeDisk":"disk13"]
expect(Device.physicalDisk(apfs) == "disk12", "APFS backing disk")
expect(Device.physicalDisk(["ParentWholeDisk":"disk2"]) == "disk2", "non-APFS disk")
expect(Device.physicalDisk([:]) == nil, "unknown drive")
let unknown = ProbeSet(keys:["Ts01","F1Ac","F1Mn"])
expect(unknown.cpu.isEmpty && unknown.gpu.isEmpty && unknown.fans == ["F1Ac"], "ignore unidentified probes and fan limits")
let arm = ProbeSet(keys:["Tp00","Te0A","Tg01","Ts00","F0Ac","F1Ac"])
expect(arm.cpu == ["Te0A","Tp00"] && arm.gpu == ["Tg01"] && arm.fans.count == 2, "Apple SMC and fans")
let alt = ProbeSet(keys:["Te00","Tf00","Tf40","Tf10","Tf20"])
expect(alt.cpu.count == 3 && alt.gpu.count == 2 && alt.fans.isEmpty, "alternate cluster channels")
let old = Counter(start:100,seconds:10)
expect(Counter(start:100,seconds:13).usage(after:old,dt:2) == 150, "multi-threaded CPU")
expect(Counter(start:101,seconds:13).usage(after:old,dt:2) == nil, "PID reuse")
expect(Counter(start:100,seconds:9).usage(after:old,dt:2) == nil, "CPU counter reset")
expect(Profile.balanced.step(2,background:true) == 10, "balanced background")
expect(Profile.economy.step(5,background:true) == 20, "economy background")
expect(Profile.live.step(1,background:false) == 1, "live foreground")
var history = History()
let epoch = Date(timeIntervalSince1970:0)
for i in 0...4000 {
    var sample = Sample()
    sample.date = epoch.addingTimeInterval(Double(i))
    history.append(sample)
}
expect(history.count == 3601 && history.first?.date == epoch.addingTimeInterval(400), "ring expiry")
expect(history.suffix(60).first?.date == epoch.addingTimeInterval(3941), "recent samples after wrap")
expect(Profile.live.step(10,background:true) == 10, "respect slower overrides")
expect(Profile.live.step(1,background:true) == 2, "real time background")
expect(Profile.economy.step(5,background:false) == 5, "energy saver foreground")
var instant = Sample()
instant.cores = [10,30]
instant.sensors = ["Tp01":54]
instant.fans = ["F0Ac":0]
model.consume(instant)
expect(model.menu.value == 20 && !model.menu.temperature, "menu CPU fallback")
expect(model.history.last?.sensors.isEmpty == true && model.history.last?.fans.isEmpty == true && model.current.sensors.count == 1, "per-probe values are live only")
instant.processor = 53.75
model.consume(instant)
expect(model.menu.value == 54 && model.menu.temperature, "menu rounds sensor reading")
print("Passed \(passed) checks")
