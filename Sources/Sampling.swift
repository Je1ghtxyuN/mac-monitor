import Foundation

enum Profile: String, CaseIterable {
    case economy = "Energy Saver", balanced = "Balanced", live = "Real Time"
    var normalInterval: Int { self == .live ? 1 : self == .balanced ? 2 : 5 }
    func step(_ interval:Int,background:Bool) -> Int {
        guard background else { return interval }
        return max(interval,self == .economy ? 20 : self == .balanced ? 10 : 2)
    }
    var processInterval: Double { self == .live ? 1 : self == .balanced ? 4 : 10 }
}

// Fixed-size circular storage. Expiry and appends do not shift older samples.
struct History: RandomAccessCollection {
    private var slots = [Sample?]()
    private var head = 0
    private(set) var count = 0
    var startIndex:Int { 0 }
    var endIndex:Int { count }
    subscript(i:Int) -> Sample { slots[(head+i)%slots.count]! }
    mutating func append(_ point:Sample) {
        let cutoff = point.date.addingTimeInterval(-3600)
        while count > 0 && (self[0].date < cutoff || count == 3601) {
            slots[head] = nil
            head = (head+1)%slots.count
            count -= 1
        }
        if count == slots.count {
            var next = Array<Sample?>(repeating:nil,count:Swift.min(3601,Swift.max(64,count*2)))
            for i in indices { next[i] = self[i] }
            slots = next
            head = 0
        }
        slots[(head+count)%slots.count] = point
        count += 1
    }
}

struct Counter {
    let start:UInt64
    let seconds:Double
    func usage(after prior:Counter?,dt:Double) -> Double? {
        guard let prior, start == prior.start, dt>0, seconds>=prior.seconds else { return nil }
        return 100*(seconds-prior.seconds)/dt
    }
}

// Used only from the serial sampling queue.
final class Processes {
    private var counters = [Int:Counter]()
    private var last = 0.0
    private var supplement = [Int:TaskRow]()
    private var lastSupplement = -Double.infinity
    private var names = [Int:String]()
    private(set) var rows = [TaskRow]()

    func read(now:Double, cadence:Double, background:Bool, force:Bool) -> [TaskRow] {
        let dt = now-last
        if !force && dt+0.15 < cadence && !rows.isEmpty { return rows }
        last = now
        var ptr: UnsafeMutablePointer<ProcessReading>?
        let n = Int(processReadings(&ptr))
        defer { free(ptr) }
        guard n>0, let ptr else {
            counters.removeAll()
            rows = Self.ps([])
            return rows
        }
        var next = [Int:Counter](), result = [TaskRow](), missing = [Int]()
        result.reserveCapacity(n)
        for i in 0..<n {
            var raw = ptr[i]
            let pid = Int(raw.pid)
            guard raw.start != 0 else { if pid>0 { missing.append(pid) }; continue }
            let counter = Counter(start:raw.start,seconds:raw.cpuSeconds)
            let percent = counter.usage(after:counters[pid],dt:dt) ?? 0
            next[pid] = counter
            let name: String
            if counters[pid]?.start == raw.start, let old = names[pid] { name = old }
            else {
                name = withUnsafeBytes(of:&raw.name) { String(decoding:$0.prefix(while:{$0 != 0}),as:UTF8.self) }
                names[pid] = name
            }
            result.append(TaskRow(id:pid,name:name,cpu:percent,mb:Double(raw.residence)/1048576))
        }
        if names.count > n*2 { names = names.filter{ next[$0.key] != nil } }
        counters = next
        // Some system processes deny libproc access. Limit ps to those PIDs.
        if !missing.isEmpty && (force || now-lastSupplement >= (background ? 30 : max(10,cadence*2))-0.15) {
            let subset = Self.ps(missing)
            supplement = Dictionary(subset.map { ($0.id,$0) },uniquingKeysWith:{first,_ in first})
            lastSupplement = now
        }
        for pid in missing {
            if let row = supplement[pid] { result.append(row) }
        }
        rows = result
        return rows
    }
    static func ps(_ pids:[Int]) -> [TaskRow] {
        let selection = pids.isEmpty ? ["-Aww"] : ["-ww","-p",pids.map(String.init).joined(separator:",")]
        let data = output("/bin/ps",selection+["-o","pid=,pcpu=,rss=,comm="])
        return String(decoding:data,as:UTF8.self).split(separator:"\n").compactMap(TaskRow.init)
    }
}
