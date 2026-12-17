# Mac Monitor 1.1 performance

In this run, total CPU fell by **59.6% with Overview open** and **90.3% when minimized**.

We tested on an M4 MacBook Air with 10 logical cores, 16 GiB of memory and macOS 15.7.3. Both versions ran natively on the same Mac, one at a time. We used the Overview page, then minimized it with no floating window open. Each row covers one 40-second observation after startup. The machine was in normal use, with other tasks running and varying memory pressure.

| Window | Version | Interval | App CPU | Child CPU | Total CPU | Mean RSS | Mean physical footprint |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Overview | 1.0 | 2 s | 3.665% | 2.925% | 6.591% | 57.00 MiB | 128.30 MiB |
| Overview | 1.1 | 2 s | 2.320% | 0.345% | 2.664% | 53.53 MiB | 143.79 MiB |
| Minimized | 1.0 | 2 s | 3.870% | 2.776% | 6.646% | 63.96 MiB | 140.45 MiB |
| Minimized | 1.1 | 10 s | 0.526% | 0.117% | 0.644% | 41.72 MiB | 79.94 MiB |

CPU is the change in process CPU time divided by elapsed time, where 100% is one logical core. Total includes reaped child processes such as `ps`. Columns are rounded separately. RSS and physical footprint are one-second averages for the app process only. The latter includes memory macOS charges to the app, which can differ from the currently resident pages. In particular, foreground footprint increased in this run despite lower RSS.

The comparison measures the default experience. Version 1.1 uses Balanced mode. Its visible process list updates roughly every four seconds and its hidden dashboard skips drawing. Version 1.0 continues sampling every two seconds when minimized. Slower sampling can miss short spikes and delay notifications. This short test does not measure battery life, capture all periodic maintenance, or establish long-run memory use. Time since launch and previously opened views can affect memory. Sensor averages are not directly comparable because 1.1 discovers additional channels.

## Reproduce

Build the standalone observer from the 1.1 checkout. Run one version of Mac Monitor at a time. Let it finish initial hardware discovery, leave Overview visible and run the observer. Minimize the window and run it again. Repeat with the other version under similar load. For a more precise estimate, repeat longer runs and alternate the order.

```sh
mkdir -p build
clang -Wall -O2 Tools/Benchmark.c -o build/benchmark
build/benchmark "$(pgrep -x MacMonitor)" 40
```

The observer reads `proc_pid_rusage` for the specified PID. It checks the process start time to avoid counting a reused PID.
