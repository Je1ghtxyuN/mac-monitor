<p align="center">
  <img src="Docs/Icon.png" width="104" alt="Mac Monitor blue pulse icon">
</p>

<h1 align="center">Mac Monitor</h1>

<p align="center">
  A simple, easy-to-use system monitor for Mac.
</p>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a> · <a href="LICENSE">MIT</a> · <a href="https://github.com/Je1ghtxyuN/mac-monitor/actions/workflows/build.yml">Build status</a>
</p>

<p align="center">
  <img src="Docs/Memory.en.png" width="760" alt="Memory breakdown, memory pressure, swap trends and processes ranked by resident memory">
  <br><em>Memory view with sample data.</em>
</p>

## Download

[Download Mac Monitor 1.1](https://github.com/Je1ghtxyuN/mac-monitor/releases/download/1.1/Mac-Monitor-1.1-arm64.zip) for Apple silicon Macs running macOS 13 or later. Unzip the archive and move Mac Monitor to Applications. The app opens in English. Choose **Settings → Language** to switch to Simplified Chinese.

The app is ad hoc signed and has not been notarized by Apple. If macOS blocks the downloaded app, you can build it from source below. The [release page](https://github.com/Je1ghtxyuN/mac-monitor/releases/tag/1.1) includes the SHA-256 checksum.

## Build from source

Use Xcode Command Line Tools with support for arm64 and a macOS 13 deployment target. Tested on a 10-core **base M4 MacBook Air** with macOS 15.7.3 and Swift 6.2.3. No third-party packages or administrator access required.

```sh
git clone https://github.com/Je1ghtxyuN/mac-monitor.git
cd mac-monitor
./build.sh
open "build/Mac Monitor.app"
```

The script builds an ad hoc signed app. You can copy it to Applications. A dash means the value is unavailable or still needs a second sample. The app uses private AppleSMC and IOReport interfaces for some readings. Mac Monitor discovers logical cores, readable sensor channels, fans, the built-in battery and the system data drive. Macs without a battery skip the battery view. If temperature sensors are unavailable, the app shows the macOS thermal state. Component power and clocks are optional Apple silicon readings.

This release targets Apple silicon only. We tested on an M4 MacBook Air. Other chips, desktop Macs and macOS 13 and 14 remain unverified.

## Explore

| View | What to look for |
| --- | --- |
| Overview | Open a metric from the dashboard or use the toolbar to pause sampling and open a floating window. |
| History | Pick a metric and a 2, 15 or 60 minute window. Select the peak or drag across the chart to see the five busiest processes at that time. Use the toolbar to export CSV. |
| Processes | Filter by name or PID, sort by a column, and select a process to copy its PID. |
| Processor | Compare core load, active clock frequencies, and estimated CPU, GPU, ANE and DRAM power. |
| Memory | Select a ring segment or legend entry. Check pressure and swap alongside physical memory. |
| Temperature | Inspect individual CPU and GPU sensors, fan speeds, battery temperature and macOS thermal state. |
| Battery | Track power, charge, estimated time remaining, cycles and daily battery health. |
| Network | Compare aggregate transfer rates with per-process traffic. |
| Storage | Check free space, disk activity, SMART status, wear and lifetime writes. |
| Settings | Choose a language, sampling mode and refresh interval. Set a CPU temperature alert and review recent events. |

## Sampling modes

| Mode | Visible | Background | Minimum process interval |
| --- | ---: | ---: | ---: |
| Energy Saver | 5 s | 20 s | 10 s |
| Balanced (default) | 2 s | 10 s | 4 s |
| Real Time | 1 s | 2 s | 1 s |

You can override the visible interval. Sampling slows when all windows are minimized, closed or covered. Background sampling never exceeds your chosen refresh rate. Process rankings update on sampling ticks. Some system process readings can lag. Longer intervals can miss brief peaks and delay alerts. Pause stops periodic sampling. Press ⌘Q to quit. See the [performance comparison and reproduction steps](Docs/Benchmarks.md).

## Reading the numbers

- **CPU and temperature.** Overall utilization averages Mach tick deltas across logical cores. Core labels follow the device tree and fall back to numbers. Temperatures average valid readings from recognized probe families. The probe set may differ from 1.0. Process CPU uses `libproc` deltas after the first reading and less frequent `ps` estimates for restricted processes. One core is 100%. Concurrent activity suggests where to investigate but cannot attribute heat to a single process.
- **Memory.** The app estimates application memory from internal pages minus purgeable pages. Wired and compressed pages count toward physical use. The remainder includes caches. Swap is on disk. Resident memory can include shared pages.
- **Power and battery.** IOReport energy deltas give component power. Clock rates are weighted by active state residency. Battery power is the absolute product of voltage and current. Wear is 100% minus the maximum capacity reported by macOS.
- **Network and storage.** Network totals use `en` interfaces. Per-process data comes from `nettop` only while the network page is selected and a window is visible and can include local traffic. Capacity uses the home volume. Disk activity follows the first physical store backing the system data volume. Health requires an internal drive that reports SMART data. Multi-drive totals are not aggregated.
- **Alerts.** Alongside the CPU threshold, alerts cover serious or critical thermal state, critical memory pressure, unplugged charge at or below 15%, and less than 10 GB free. Identical consecutive alerts are grouped.

## Privacy

No telemetry or cloud service. The last hour of samples and top CPU processes, plus up to 100 alert snapshots, stay in memory until quit. The app saves preferences and one battery health record per day locally. Exported CSV files include timestamps, metrics and the top PID. The chart connects readings across sampling gaps.

## Development

After building, run `./test.sh` for hardware-independent checks. Run the hardware check to see which channels your Mac exposes.

```sh
"build/Mac Monitor.app/Contents/MacOS/MacMonitor" --check
```

See [Contributing](CONTRIBUTING.md) and the [MIT license](LICENSE). Design references include [Stats](https://github.com/exelban/stats), [eul](https://github.com/gao-sun/eul), [Hot](https://github.com/macmade/Hot), [asitop](https://github.com/tlkh/asitop) and [macmon](https://github.com/vladkens/macmon). Hardware references include the [SMC key map](https://github.com/sebhildebrandt/macos-smc/blob/main/docs/smc-keys.md) and [IOReport channel notes](https://github.com/si-software-lab/siliconscope/blob/main/docs/ioreport-channels.md).
