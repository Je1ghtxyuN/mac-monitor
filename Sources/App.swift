import SwiftUI

@main
struct MacMonitor: App {
    @StateObject private var model = Monitor()
    init() {
        if CommandLine.arguments.contains("--check") { selfCheck() }
    }
    var body: some Scene {
        Window("Mac Monitor",id:"main") {
            Dashboard(model:model)
                .onAppear { model.start(); NSApp.activate(ignoringOtherApps:true) }
        }.windowToolbarStyle(.unified).defaultSize(width:1030,height:750)
        Window("实时监控",id:"mini") {
            Mini(model:model).onAppear { model.start() }
        }.windowLevel(.floating).windowResizability(.contentSize)
            .defaultLaunchBehavior(.suppressed)
        MenuBarExtra {
            MenuPanel(model:model)
        } label: {
            if !model.warning.isEmpty {
                Label("提醒",systemImage:"exclamationmark.triangle.fill")
            } else if model.paused {
                Image(systemName:"pause.circle")
            } else {
                HStack {
                    Image(systemName:"waveform.path.ecg")
                    Text(fmt(model.current.processor,"°"))
                }
            }
        }.menuBarExtraStyle(.window)
    }
}

struct Mini: View {
    @ObservedObject var model: Monitor
    @Environment(\.openWindow) var open
    var s: Sample { model.current }
    var body: some View {
        VStack(spacing:10) {
            HStack {
                Text("CPU").foregroundStyle(.secondary)
                Text(fmt(s.cpu))
                Spacer()
                Text(fmt(s.processor,"°C")).foregroundStyle(.orange)
                Button { model.toggle() } label: { Image(systemName:model.paused ? "play.fill":"pause.fill") }
                Button { open(id:"main"); NSApp.activate(ignoringOtherApps:true) } label: { Image(systemName:"arrow.up.right.square") }
            }.buttonStyle(.plain)
            Spark(points:model.history.suffix(40).map(\.cpu),color:.blue,ceiling:100).frame(height:34)
            HStack {
                Text("内存").foregroundStyle(.secondary)
                Text(fmt(s.percent))
                Spacer()
                Text("↓ " + rate(s.download))
            }
            if !model.warning.isEmpty { Text(model.warning).foregroundStyle(.orange) }
        }.monospacedDigit().padding(14).frame(width:260)
    }
}

struct MenuPanel: View {
    @ObservedObject var model: Monitor
    @Environment(\.openWindow) var open
    var body: some View {
        VStack(spacing:10) {
            Mini(model:model)
            Divider()
            HStack {
                Label(fmt(model.current.chargePct),systemImage:"battery.75percent")
                Spacer()
                Text("GPU  " + fmt(model.current.load))
            }.padding(.horizontal)
            HStack {
                Button("总览") { open(id:"main"); NSApp.activate(ignoringOtherApps:true) }
                Button("悬浮窗") { open(id:"mini") }
                Spacer()
                Button("退出") { NSApp.terminate(nil) }
            }.padding([.horizontal,.bottom])
        }.frame(width:260).onAppear { model.start() }
    }
}
