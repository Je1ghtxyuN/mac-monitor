import SwiftUI
import Charts

func fmt(_ v: Double?, _ unit: String = "%", digits: Int = 0) -> String {
    guard let v, v.isFinite else { return "—" }
    return String(format:"%.*f",digits,v) + unit
}
func rate(_ bytes: Double?) -> String {
    guard let bytes else { return "—" }
    return amount(bytes) + "/s"
}
func amount(_ bytes: Double) -> String {
    for (scale,unit) in [(1e12," TB"),(1e9," GB"),(1e6," MB"),(1e3," KB")] where bytes >= scale {
        return fmt(bytes/scale,unit,digits:1)
    }
    return fmt(bytes," B")
}
func timeText(_ date: Date) -> String { date.formatted(date:.omitted,time:.standard) }
func temp(_ v: Double?) -> String { fmt(v,"°C",digits:1) }
func gb(_ v: Double?) -> String { fmt(v," GiB",digits:2) }
func powerText(_ v: Double?) -> String { fmt(v," W",digits:2) }

extension View {
    func panel(_ padding: CGFloat = 18) -> some View {
        self.padding(padding).frame(maxWidth:.infinity,alignment:.leading)
            .background(.background,in:RoundedRectangle(cornerRadius:12))
            .overlay(RoundedRectangle(cornerRadius:12).stroke(.primary.opacity(0.07)))

    }
    func note() -> some View { font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true) }
}

struct Spark: View {
    let points: [Double?]
    let color: Color
    let ceiling: Double
    var body: some View {
        Canvas { ctx,size in
            var line = Path(), fill = Path()
            let w = size.width-6, h = size.height-6
            let top = max(ceiling,points.compactMap{$0}.max() ?? 0,1)
            var last: CGPoint?
            for (i,v) in points.enumerated() {
                guard let v else { last = nil; continue }
                let x = 3 + w * CGFloat(i) / CGFloat(max(1,points.count-1))
                let y = 3 + h * (1-CGFloat(v/top))
                let p = CGPoint(x:x,y:y)
                if let a = last {
                    line.addLine(to:p)
                    fill.move(to:a)
                    fill.addLine(to:p)
                    fill.addLine(to:CGPoint(x:x,y:size.height))
                    fill.addLine(to:CGPoint(x:a.x,y:size.height))
                    fill.closeSubpath()
                } else { line.move(to:p) }
                last = p
            }
            let shade = Gradient(colors:[color.opacity(0.28),color.opacity(0.015)])
            ctx.fill(fill,with:.linearGradient(shade,startPoint:.zero,endPoint:CGPoint(x:0,y:size.height)))
            ctx.stroke(line,with:.color(color),style:StrokeStyle(lineWidth:2,lineJoin:.round))
            if let p = last {
                ctx.fill(Path(ellipseIn:CGRect(x:p.x-3,y:p.y-3,width:6,height:6)),with:.color(color))
            }
        }
    }
}

struct Stat: View {
    let label, value, detail: String
    let icon: String
    let tint: Color
    var points: [Double?] = []
    var ceiling: Double = 100
    init(_ label:String,_ value:String,_ detail:String,_ icon:String,_ tint:Color,_ points:[Double?] = [],max:Double = 100) {
        self.label=label; self.value=value; self.detail=detail; self.icon=icon; self.tint=tint
        self.points=points; self.ceiling=max
    }
    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            Label {
                Text(label).foregroundStyle(.secondary)
            } icon: {
                Image(systemName:icon).foregroundStyle(tint)
            }.font(.system(size:13,weight:.medium))
            Text(value).font(.system(size:26,weight:.medium)).monospacedDigit()
            if !detail.isEmpty { Text(detail).foregroundStyle(.secondary) }
            if !points.isEmpty { Spark(points:points,color:tint,ceiling:ceiling).frame(height:52) }
        }.lineLimit(1).minimumScaleFactor(0.72).panel(16)
    }
}

struct Block<Content:View>: View {
    let title: String
    let content: Content
    init(_ title:String,@ViewBuilder content:()->Content) {
        self.title=title; self.content=content()
    }
    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            Text(title).font(.headline)
            content
        }.panel()
    }
}

struct Rows: View {
    let items: [(String,String)]
    init(_ items:[(String,String)]) { self.items = items }
    var body: some View {
        VStack(spacing:12) {
            ForEach(items.indices,id:\.self) { i in
                HStack {
                    Text(items[i].0).foregroundStyle(.secondary)
                    Spacer()
                    Text(items[i].1).monospacedDigit().fontWeight(.medium)
                }
            }
        }
    }
}

struct MemoryRing: View {
    @Environment(\.appLanguage) private var language
    let s: Sample
    @State private var selected: Double?
    var names: [String] { [language("Apps"),language("Wired"),language("Compressed"),language("Other & free")] }
    let colors: [Color] = [.blue,.indigo,.orange,.secondary.opacity(0.23)]
    var values: [Double] { s.parts + [max(0,ram-(s.memory ?? 0))] }
    var focus: Int? {
        guard let selected else { return nil }
        var sum = 0.0
        for i in values.indices {
            sum += values[i]
            if selected < sum { return i }
        }
        return nil
    }
    var body: some View {
        if s.parts.count == 3 {
            HStack(spacing:18) {
                Chart(values.indices,id:\.self) { i in
                    SectorMark(angle:.value("GiB",values[i]),innerRadius:.ratio(0.74),angularInset:1)
                        .cornerRadius(4).foregroundStyle(colors[i]).opacity(focus == nil || focus == i ? 1:0.45)
                }.chartAngleSelection(value:$selected).frame(width:138,height:138)
                    .overlay {
                        VStack(spacing:2) {
                            Text(fmt(focus.map { values[$0]/ram*100 } ?? s.percent))
                                .font(.system(size:24,weight:.semibold,design:.rounded))
                            Text(focus.map { names[$0] } ?? language("Used")).font(.caption).foregroundStyle(.secondary)
                        }.allowsHitTesting(false)
                    }
                VStack(spacing:13) {
                    ForEach(names.indices,id:\.self) { i in
                        Button {
                            selected = focus == i ? nil : values.prefix(i).reduce(0,+) + values[i]/2
                        } label: {
                            HStack(spacing:6) {
                                Circle().fill(colors[i]).frame(width:8,height:8)
                                Text(names[i])
                                Spacer(minLength:2)
                                Text(gb(values[i])).monospacedDigit().foregroundStyle(.secondary)
                            }.lineLimit(1).minimumScaleFactor(0.82).fontWeight(focus == i ? .bold : .regular).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
        } else { Text(language("Waiting for memory data")).note() }
    }
}

struct Cores: View {
    @Environment(\.appLanguage) private var language
    let s: Sample
    var body: some View {
        HStack(alignment:.bottom,spacing:5) {
            ForEach(s.cores.indices,id:\.self) { i in
                let color: Color = i < 6 ? .teal : .blue
                VStack(spacing:8) {
                    Text(fmt(s.cores[i])).font(.caption2.monospacedDigit())
                    ZStack(alignment:.bottom) {
                        RoundedRectangle(cornerRadius:5).fill(color.opacity(0.10))
                        RoundedRectangle(cornerRadius:5).fill(color.gradient).frame(height:max(2,0.86*s.cores[i]))
                    }.frame(maxWidth:24).frame(height:86)
                    Text(i < 6 ? "E\(i+1)" : "P\(i-5)").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth:.infinity)
            }
        }.frame(height:138).overlay { if s.cores.isEmpty { Text(language("Sampling…")).note() } }
    }
}
