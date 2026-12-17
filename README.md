<p align="center">
  <img src="Docs/Icon.png" width="104" alt="Mac Monitor blue pulse icon">
</p>

<h1 align="center">Mac Monitor</h1>

<p align="center">
  A native macOS monitor for Apple Silicon. Trace a temperature spike back to the processes that were busy at the time.
</p>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a> · <a href="LICENSE">MIT</a> · <a href="https://github.com/Je1ghtxyuN/mac-monitor/actions/workflows/build.yml">Build status</a>
</p>

<p align="center">
  <img src="Docs/Memory.png" width="760" alt="Memory breakdown, memory pressure, swap trends and processes ranked by resident memory">
  <br><em>Memory view with sample data. The interface is currently in Simplified Chinese.</em>
</p>

## Build and run

Requires macOS 15 or later and Xcode Command Line Tools. Tested on a 10-core **base M4 MacBook Air** with macOS 15.7.3 and Swift 6.2.3. No third-party packages or administrator access required.

```sh
git clone https://github.com/Je1ghtxyuN/mac-monitor.git
cd mac-monitor
./build.sh
open "build/Mac Monitor.app"
```

The script builds an ad hoc signed app. You can copy it to Applications. A dash means the value is unavailable or still needs a second sample. The app uses private AppleSMC and IOReport interfaces for some readings. Chip temperatures, clocks and component power are currently enabled only on the base M4. Other Macs may show partial data.

## Explore

| View | What to look for |
| --- | --- |
| Overview · 总览 | Open a metric from the dashboard or use the toolbar to pause sampling and open a floating window. |
| History · 历史 | Pick a metric and a 2, 15 or 60 minute window. Select the peak or drag across the chart to see the five busiest processes at that time. Use the toolbar to export CSV. |
| Processes · 进程 | Filter by name or PID, sort by a column, and select a process to copy its PID. |
| Processor · 处理器 | Compare core load, active clock frequencies, and estimated CPU, GPU, ANE and DRAM power. |
| Memory · 内存 | Select a ring segment or legend entry. Check pressure and swap alongside physical memory. |
| Temperature · 温度 | Inspect individual CPU and GPU sensors, battery temperature and macOS thermal state. |
| Battery · 电池 | Track power, charge, estimated time remaining, cycles and daily battery health. |
| Network · 网络 | Compare aggregate transfer rates with per-process traffic. |
| Storage · 存储 | Check free space, disk activity, SMART status, wear and lifetime writes. |
| Settings · 设置 | Choose a 1, 2, 5 or 10 second interval. Set a CPU temperature alert and review recent events. |

Closing the main window keeps sampling active. Use the menu bar or ⌘Q to quit.

## Reading the numbers

- **CPU and temperature.** Overall utilization averages Mach tick deltas across logical cores. E/P labels assume the tested 6+4 layout. Temperature averages use up to 12 CPU and 8 GPU probes. Process CPU comes from `ps`, where one core is 100%. Concurrent activity suggests where to investigate but cannot attribute heat to a single process.
- **Memory.** The app estimates application memory from internal pages minus purgeable pages. Wired and compressed pages count toward physical use. The remainder includes caches. Swap is on disk. Resident memory can include shared pages.
- **Power and battery.** IOReport energy deltas give component power. Clock rates are weighted by active state residency. Battery power is the absolute product of voltage and current. Wear is 100% minus the maximum capacity reported by macOS.
- **Network and storage.** Network totals use `en` interfaces. Per-process data comes from `nettop` only while the network page is selected and can include local traffic. Storage uses the home volume, the first block storage driver and internal `disk0`. Multi-drive setups are unverified.
- **Alerts.** Alongside the CPU threshold, alerts cover serious or critical thermal state, critical memory pressure, unplugged charge at or below 15%, and less than 10 GB free. Identical consecutive alerts are grouped.

## Privacy

No telemetry or cloud service. The last hour of samples and top CPU processes, plus up to 100 alert snapshots, stay in memory until quit. The app saves preferences and one battery health record per day locally. Exported CSV files include timestamps, metrics and the top PID. The chart connects readings across sampling gaps.

## Development

After building, run `./test.sh` for hardware-independent checks. On the supported M4 MacBook Air, run the live check with:

```sh
"build/Mac Monitor.app/Contents/MacOS/MacMonitor" --check
```

See [Contributing](CONTRIBUTING.md) and the [MIT license](LICENSE). Design references include [Stats](https://github.com/exelban/stats), [eul](https://github.com/gao-sun/eul), [Hot](https://github.com/macmade/Hot), [asitop](https://github.com/tlkh/asitop) and [macmon](https://github.com/vladkens/macmon). Hardware references include the [SMC key map](https://github.com/sebhildebrandt/macos-smc/blob/main/docs/smc-keys.md) and [IOReport channel notes](https://github.com/si-software-lab/siliconscope/blob/main/docs/ioreport-channels.md).
