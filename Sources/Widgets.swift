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
                Canvas { context, size in
                    var angle = -90.0
                    let center = CGPoint(x:size.width/2,y:size.height/2)
                    for i in values.indices {
                        let end = angle + 360 * values[i] / max(ram,values.reduce(0,+))
                        if end-angle > 2 {
                            var arc = Path()
                            arc.addArc(center:center,radius:size.width*0.43,
                                       startAngle:.degrees(angle+1),endAngle:.degrees(end-1),clockwise:false)
                            let color = colors[i].opacity(focus == nil || focus == i ? 1 : 0.45)
                            context.stroke(arc,with:.color(color),lineWidth:size.width*0.126)
                        }
                        angle = end
                    }
                }.frame(width:138,height:138).contentShape(Circle())
                    .gesture(DragGesture(minimumDistance:0).onChanged { value in
                        let x=value.location.x-69, y=value.location.y-69
                        if hypot(x,y)<50 { selected=nil; return }
                        let angle=atan2(x,-y)
                        selected = (angle < 0 ? angle+2*Double.pi : angle)/(2*Double.pi)*ram
                    })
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
    let loads: [Double]
    init(s: Sample) { loads = s.cores }
    func label(_ i: Int) -> String {
        Device.labels.indices.contains(i) ? Device.labels[i] : "#\(i+1)"
    }
    var body: some View {
        let columns = max(1,min(loads.count,10))
        let rows = max(1,(loads.count+columns-1)/columns)
        Canvas { context,size in
            let stride = size.width/CGFloat(columns)
            let width = min(24,stride*0.8)
            for (i,load) in loads.enumerated() {
                let name = label(i)
                let color:Color = name.hasPrefix("E") ? .teal : .blue
                let x = (CGFloat(i%columns)+0.5)*stride
                let y = CGFloat(i/columns)*138
                let height = max(2,0.86*load)
                let back = CGRect(x:x-width/2,y:y+26,width:width,height:86)
                let bar = CGRect(x:x-width/2,y:y+112-height,width:width,height:height)
                context.fill(Path(roundedRect:back,cornerRadius:5),with:.color(color.opacity(0.1)))
                context.fill(Path(roundedRect:bar,cornerRadius:5),with:.color(color))
                context.draw(Text(fmt(load)).font(.caption2.monospacedDigit()),at:CGPoint(x:x,y:y+10))
                context.draw(Text(name).font(.caption).foregroundColor(.secondary),at:CGPoint(x:x,y:y+128))
            }
        }
        .frame(height:CGFloat(rows*138))
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(Text(loads.indices.map { label($0)+" "+fmt(loads[$0]) }.joined(separator:", ")))
        .overlay { if loads.isEmpty { Text(language("Sampling…")).note() } }
    }
}
