import Foundation
import IOKit

func number(_ entry: io_registry_entry_t, _ key: String) -> NSNumber? {
    IORegistryEntryCreateCFProperty(entry,key as CFString,nil,0)?.takeRetainedValue() as? NSNumber
}

func serviceExists(_ name: String) -> Bool {
    let entry = IOServiceGetMatchingService(0,IOServiceMatching(name))
    guard entry != 0 else { return false }
    IOObjectRelease(entry)
    return true
}

enum Device {
    static let hasBattery = serviceExists("AppleSmartBattery")
    static let labels = topology()

    static func coreLabels(_ clusters: [Int:String], count: Int) -> [String] {
        var numbers = [String:Int]()
        return (0..<count).map { i in
            guard let kind = clusters[i], ["E","P","M","S"].contains(kind) else { return "#\(i+1)" }
            numbers[kind,default:0] += 1
            return kind + String(numbers[kind]!)
        }
    }

    private static func topology() -> [String] {
        let count = ProcessInfo.processInfo.processorCount
        var clusters = [Int:String]()
        let root = IORegistryEntryFromPath(0,"IODeviceTree:/cpus")
        guard root != 0 else { return coreLabels([:],count:count) }
        defer { IOObjectRelease(root) }
        var iter: io_iterator_t = 0
        if IORegistryEntryGetChildIterator(root,"IODeviceTree",&iter) == KERN_SUCCESS {
            defer { IOObjectRelease(iter) }
            while true {
                let node = IOIteratorNext(iter)
                if node == 0 { break }
                defer { IOObjectRelease(node) }
                guard let index = number(node,"logical-cpu-id")?.intValue,
                      let data = IORegistryEntryCreateCFProperty(node,"cluster-type" as CFString,nil,0)?.takeRetainedValue() as? Data,
                      let code = data.first else { continue }
                clusters[index] = String(UnicodeScalar(code))
            }
        }
        return coreLabels(clusters,count:count)
    }

    static func physicalDisk(_ volume:[String:Any]) -> String? {
        let stores = volume["APFSPhysicalStores"] as? [[String:Any]]
        if let partition = stores?.first?["APFSPhysicalStore"] as? String,
           let range = partition.range(of:"^disk[0-9]+(?=s[0-9]+$)",options:.regularExpression) {
            return String(partition[range])
        }
        return volume["ParentWholeDisk"] as? String
    }
    static let diskID: String? = {
        let data = output("/usr/sbin/diskutil",["info","-plist","/System/Volumes/Data"])
        guard let volume = try? PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any] else { return nil }
        return physicalDisk(volume)
    }()

    static func diskTotals() -> Pair? {
        guard let id = diskID else { return nil }
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(0,IOServiceMatching("IOBlockStorageDriver"),&iter) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iter) }
        while true {
            let node = IOIteratorNext(iter)
            guard node != 0 else { return nil }
            defer { IOObjectRelease(node) }
            let flags = IOOptionBits(kIORegistryIterateRecursively)
            guard let name = IORegistryEntrySearchCFProperty(node,"IOService","BSD Name" as CFString,nil,flags) as? String, name == id,
                  let stats = IORegistryEntryCreateCFProperty(node,"Statistics" as CFString,nil,0)?.takeRetainedValue() as? [String:NSNumber],
                  let r = stats["Bytes (Read)"], let w = stats["Bytes (Write)"] else { continue }
            return Pair(a:r.doubleValue,b:w.doubleValue)
        }
    }
}

// Only use channel families known to represent CPU, GPU, battery and fan speed.
struct ProbeSet {
    var cpu:[String], gpu:[String], fans:[String]
    static let current: ProbeSet = {
        var ids = [UInt32](repeating:0,count:4096)
        let count = discoverSensors(&ids,Int32(ids.count))
        let names = ids.prefix(Int(count)).compactMap { id -> String? in
            var key = id.bigEndian
            return withUnsafeBytes(of:&key) { bytes in
                guard bytes.allSatisfy({ (32...126).contains($0) }) else { return nil }
                return String(decoding:bytes,as:UTF8.self)
            }
        }
        return ProbeSet(keys:names)
    }()
    init(keys:[String]) {
        let found = Set(keys)
        let fallback = "Tp01 Tp05 Tp09 Tp0D Tp0V Tp0Y Tp0b Tp0e Te05 Te0S Te09 Te0H Tg0G Tg0H Tg0K Tg0L Tg0d Tg0e Tg0j Tg0k"
        let candidates = found.isEmpty ? Set(fallback.split(separator:" ").map(String.init)) : found
        cpu = candidates.filter { $0.hasPrefix("Tp") || $0.hasPrefix("Te") }.sorted()
        gpu = candidates.filter { $0.hasPrefix("Tg") }.sorted()
        if !candidates.contains(where:{$0.hasPrefix("Tp")}) {
            cpu += candidates.filter { $0.hasPrefix("Tf0") || $0.hasPrefix("Tf4") }.sorted()
            if gpu.isEmpty { gpu = candidates.filter { $0.hasPrefix("Tf1") || $0.hasPrefix("Tf2") }.sorted() }
        }
        fans = found.filter { $0.count == 4 && $0.hasPrefix("F") && $0.hasSuffix("Ac") }.sorted()
        if found.isEmpty { fans = ["F0Ac","F1Ac"] }
    }
    func read(_ sample: inout Sample) {
        func mean(_ keys:[String]) -> Double? {
            var sum=0.0, count=0
            for key in keys {
                let v = Double(sensor(key))
                guard v > 0, v < 130, v != 15 else { continue }
                sample.sensors[key] = v
                sum += v
                count += 1
            }
            return count > 0 ? sum/Double(count) : nil
        }
        sample.processor = mean(cpu)
        sample.gpu = mean(gpu)
        for fan in fans {
            let rpm = Double(sensor(fan))
            if (0...30000).contains(rpm) { sample.fans[fan] = rpm }
        }
    }
}
