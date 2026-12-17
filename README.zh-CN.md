<p align="center">
  <img src="Docs/Icon.png" width="104" alt="Mac Monitor 蓝色波形图标">
</p>

<h1 align="center">Mac Monitor</h1>

<p align="center">一款简洁易用的 Mac 系统监控工具。</p>

<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong> · <a href="LICENSE">MIT</a> · <a href="https://github.com/Je1ghtxyuN/mac-monitor/actions/workflows/build.yml">构建状态</a>
</p>

<p align="center">
  <img src="Docs/Memory.png" width="760" alt="内存构成、内存压力、交换空间趋势与进程排行">
  <br><em>内存页预览，使用模拟数据。</em>
</p>

## 下载

[下载 Mac Monitor 1.0](https://github.com/Je1ghtxyuN/mac-monitor/releases/download/1.0/Mac-Monitor-1.0-arm64.zip)，适用于搭载 Apple 芯片且运行 macOS 15 或更高版本的 Mac。解压后将应用移入「应用程序」。首次启动默认使用英文，在 **Settings → Language** 中选择「简体中文」即可切换。

应用采用本地临时签名，尚未通过 Apple 公证。如果 macOS 阻止打开下载的应用，可按下方步骤从源码构建。[发布页](https://github.com/Je1ghtxyuN/mac-monitor/releases/tag/1.0)提供 SHA-256 校验文件。

## 从源码构建

需要 macOS 15 或更高版本和 Xcode Command Line Tools。实测环境为 **10 核基础款 M4 MacBook Air**、macOS 15.7.3、Swift 6.2.3。无需管理员权限或第三方依赖。

```sh
git clone https://github.com/Je1ghtxyuN/mac-monitor.git
cd mac-monitor
./build.sh
open "build/Mac Monitor.app"
```

构建脚本会生成本地临时签名的应用，可复制到「应用程序」文件夹。横线表示数据不可用或还在等待第二次采样。部分数据依赖非公开的 AppleSMC 和 IOReport 接口。芯片温度、频率和组件功耗目前仅在基础款 M4 上启用，其他机型可能只显示部分指标。

## 功能

| 页面 | 用法 |
| --- | --- |
| 总览 | 点选卡片进入详情，使用工具栏暂停采样或打开置顶悬浮窗。 |
| 历史 | 选择指标和 2、15 或 60 分钟范围。点峰值或拖动曲线查看同期处理器占用前五名，使用工具栏导出表格。 |
| 进程 | 按名称或进程号搜索，点击列标题排序，选中进程可复制进程号。 |
| 处理器 | 比较每核负载、活跃频率和 处理器、图形处理器、神经网络引擎和内存 的估算功耗。 |
| 内存 | 点选环图或图例查看分项比例，对照内存压力与交换空间。 |
| 温度 | 查看 处理器和图形处理器各探头的温度、电池温度及系统热压力。 |
| 电池 | 查看电量、功率、预计剩余时间、循环次数和每日健康度。 |
| 网络 | 对照总传输速率与按进程统计的流量。 |
| 存储 | 查看可用空间、读写速率、硬盘自检状态、寿命用量与累计写入。 |
| 设置 | 选择界面语言和采样间隔，设置温度阈值，回看提醒发生时的负载。 |

关闭主窗口后仍会采样，可从菜单栏退出或按 ⌘Q。

## 如何理解数据

- **处理器与温度**　总使用率取各逻辑核 Mach 忙碌计数差分的平均值，核心标记按实测的 6 能效核和 4 性能核排列。CPU 与 GPU 分别取最多 12 个和 8 个探头的平均值。进程 CPU 来自 `ps`，单核为 100%。同期活动可帮助排查负载来源，无法直接推算单个进程产生的热量。
- **内存**　应用内存按内部页减去可清除页估算，物理占用还包括有线和压缩内存，剩余部分包括文件缓存等。交换空间位于磁盘。各进程的驻留内存可能包含共享页。
- **功耗与电池**　组件功耗通过 IOReport 能耗差值估算，频率根据活跃档位驻留时间加权。电池端功率取电压与电流乘积的绝对值，容量损耗为 100% 减去 macOS 报告的最大容量。
- **网络与磁盘**　网络总量统计 `en` 接口，仅选中网络页时使用 `nettop` 采集进程流量，可能包含本地通信。存储数据取用户目录所在卷、首个块存储驱动和内置 `disk0`，多磁盘环境尚未验证。
- **提醒**　除 CPU 温度阈值外，还会检测热压力较高或严重、内存紧张、未接电源且电量不高于 15%、磁盘可用空间不足 10 GB。连续相同的提醒会合并。

## 隐私

没有遥测或云服务。最近一小时的指标、各采样点的 CPU 前五名和最多 100 条提醒快照只保留在内存中，退出应用后清空。偏好设置与每日一条的电池健康记录保存在本机。导出的 CSV 含时间戳、指标和最高负载进程的 PID。暂停或睡眠期间不补样，曲线会连接间隔两端。

## 开发

构建后运行 `./test.sh` 可执行不依赖具体机型的测试。在上述 M4 MacBook Air 上可执行硬件自检。

```sh
"build/Mac Monitor.app/Contents/MacOS/MacMonitor" --check
```

参阅[贡献指南](CONTRIBUTING.md)和 [MIT 许可证](LICENSE)。设计参考了 [Stats](https://github.com/exelban/stats)、[eul](https://github.com/gao-sun/eul)、[Hot](https://github.com/macmade/Hot)、[asitop](https://github.com/tlkh/asitop) 和 [macmon](https://github.com/vladkens/macmon)。硬件资料参考 [SMC 键名表](https://github.com/sebhildebrandt/macos-smc/blob/main/docs/smc-keys.md)和 [IOReport 通道说明](https://github.com/si-software-lab/siliconscope/blob/main/docs/ioreport-channels.md)。
