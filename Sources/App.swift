import SwiftUI

@main
struct MacMonitor: App {
    @StateObject private var model = Monitor()
    var language: AppLanguage { model.language }
    init() {
        if CommandLine.arguments.contains("--check") { selfCheck() }
    }
    var body: some Scene {
        Window("Mac Monitor",id:"main") {
            Dashboard(model:model)
                .onAppear { model.start(); NSApp.activate(ignoringOtherApps:true) }
        }.windowToolbarStyle(.unified).defaultSize(width:1030,height:750)
        MenuBarExtra {
            MenuPanel(model:model,live:model.live)
        } label: {
            if !model.warning.isEmpty {
                Label(language("Alert"),systemImage:"exclamationmark.triangle.fill")
            } else if model.paused {
                Image(systemName:"pause.circle")
            } else {
                MenuValue(reading:model.menu)
            }
        }.menuBarExtraStyle(.window)
    }
}

struct MenuValue: View {
    @ObservedObject var reading: MenuReading
    var body: some View {
        HStack {
            Image(systemName:"waveform.path.ecg")
            Text(fmt(reading.value,reading.temperature ? "°":"%"))
        }
    }
}

struct Mini: View {
    @ObservedObject var model: Monitor
    @ObservedObject var live: LiveFeed
    var language: AppLanguage { model.language }
    @Environment(\.openWindow) var open
    var s: Sample { model.current }
    var body: some View {
        VStack(spacing:10) {
            HStack {
                Text("CPU").foregroundStyle(.secondary)
                Text(fmt(s.cpu))
                Spacer()
                if let degrees = s.processor { Text(fmt(degrees,"°C")).foregroundStyle(.orange) }
                Button { model.toggle() } label: { Image(systemName:model.paused ? "play.fill":"pause.fill") }
                    .help(language(model.paused ? "Resume sampling":"Pause sampling"))
                Button { open(id:"main"); NSApp.activate(ignoringOtherApps:true) } label: { Image(systemName:"arrow.up.right.square") }.help(language("Overview"))
            }.buttonStyle(.plain)
            Spark(points:model.history.suffix(40).map(\.cpu),color:.blue,ceiling:100).frame(height:34)
            HStack {
                Text(language("Memory")).foregroundStyle(.secondary)
                Text(fmt(s.percent))
                Spacer()
                Text("↓ " + rate(s.download))
            }
            if !model.warning.isEmpty { Text(language.alert(model.warning)).foregroundStyle(.orange) }
        }.monospacedDigit().padding(14).frame(width:260)
    }
}

struct MenuPanel: View {
    @ObservedObject var model: Monitor
    @ObservedObject var live: LiveFeed
    var language: AppLanguage { model.language }
    @Environment(\.openWindow) var open
    var body: some View {
        VStack(spacing:10) {
            Mini(model:model,live:model.live)
            Divider()
            HStack {
                if Device.hasBattery { Label(fmt(model.current.chargePct),systemImage:"battery.75percent") }
                Spacer()
                if let gpu = model.current.load { Text("GPU  " + fmt(gpu)) }
            }.padding(.horizontal)
            HStack {
                Button(language("Overview")) { open(id:"main"); NSApp.activate(ignoringOtherApps:true) }
                Button(language("Mini Monitor")) { MiniPanel.show(model) }
                Spacer()
                Button(language("Quit")) { NSApp.terminate(nil) }
            }.padding([.horizontal,.bottom])
        }.frame(width:260).onAppear { model.start() }
    }
}

@MainActor
enum MiniPanel {
    private static var panel: NSPanel?
    static func show(_ model:Monitor) {
        if panel == nil {
            let window = NSPanel(contentRect:NSRect(x:0,y:0,width:260,height:120),
                                 styleMask:[.titled,.closable,.utilityWindow],backing:.buffered,defer:false)
            window.isReleasedWhenClosed = false
            window.hidesOnDeactivate = false
            window.level = .floating
            window.contentViewController = NSHostingController(rootView:Mini(model:model,live:model.live))
            window.center()
            panel = window
        }
        panel?.title = model.language("Live Monitor")
        panel?.makeKeyAndOrderFront(nil)
    }
}
