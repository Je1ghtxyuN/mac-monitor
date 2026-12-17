import SwiftUI

struct TopRows: View {
    let rows: [TaskRow]
    var byMemory = false
    var body: some View {
        VStack(spacing:10) {
            HStack {
                Text("进程")
                Spacer()
                Text("PID").frame(width:70,alignment:.trailing)
                Text(byMemory ? "CPU":"CPU ↓").frame(width:96,alignment:.trailing)
                Text(byMemory ? "内存 ↓" : "内存").frame(width:124,alignment:.trailing)
            }.note()
            Divider()
            ForEach(rows) { row in
                HStack {
                    Text(row.name).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Text(String(row.id)).foregroundStyle(.secondary).frame(width:70,alignment:.trailing)
                    Text(fmt(row.cpu,"%",digits:1)).frame(width:96,alignment:.trailing)
                    Text(fmt(row.mb," MiB",digits:1)).frame(width:124,alignment:.trailing)
                        .background(alignment:.leading) {
                            if byMemory {
                                RoundedRectangle(cornerRadius:4).fill(.blue.opacity(0.09))
                                    .frame(width:124*row.mb/max(1,rows.first?.mb ?? 1),height:21)
                            }
                        }
                }.monospacedDigit()
            }
        }
    }
}

struct TaskList: View {
    let rows: [TaskRow]
    @State private var query = ""
    @State private var sort = [KeyPathComparator(\TaskRow.cpu,order:.reverse)]
    @State private var selection: Int?
    @State private var active = false
    var filtered: [TaskRow] {
        rows.filter {
            (!active || $0.cpu >= 1) && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || String($0.id).contains(query))
        }.sorted(using:sort)
    }
    var body: some View {
        let result = filtered
        VStack(spacing:14) {
            HStack {
                Text("\(result.count) 项").font(.headline)
                Spacer()
                Toggle("CPU ≥ 1%",isOn:$active)
                TextField("搜索进程或 PID",text:$query).textFieldStyle(.roundedBorder).frame(width:210)
            }
            Table(result,selection:$selection,sortOrder:$sort) {
                TableColumn("进程名称",value:\.name)
                TableColumn("PID",value:\.id) { Text(String($0.id)) }.width(78)
                TableColumn("CPU",value:\.cpu) { row in
                    HStack {
                        ProgressView(value:min(1,max(0,row.cpu/100))).frame(width:65)
                        Text(fmt(row.cpu,"%",digits:1))
                    }
                }.width(140)
                TableColumn("驻留内存",value:\.mb) { Text(fmt($0.mb," MiB",digits:1)) }.width(118)
            }.monospacedDigit().overlay { if result.isEmpty { Text("暂无匹配进程") } }
            if let row = result.first(where:{$0.id == selection}) {
                HStack {
                    Text(row.name).font(.headline).lineLimit(1)
                    Spacer()
                    Text("PID \(row.id)  ·  " + fmt(row.cpu,"%",digits:1) + "  ·  " + fmt(row.mb," MiB",digits:1))
                    Button("复制 PID") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(String(row.id),forType:.string)
                    }
                }.panel(12)
            }
        }
    }
}
