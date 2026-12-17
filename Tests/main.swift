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
print("Passed \(passed) checks")
