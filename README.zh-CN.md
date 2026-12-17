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

[下载 Mac Monitor 1.1](https://github.com/Je1ghtxyuN/mac-monitor/releases/download/1.1/Mac-Monitor-1.1-arm64.zip)，适用于搭载 Apple 芯片且运行 macOS 13 或更高版本的 Mac。解压后将应用移入「应用程序」。首次启动默认使用英文，在 **Settings → Language** 中选择「简体中文」即可切换。

应用采用本地临时签名，尚未通过 Apple 公证。如果 macOS 阻止打开下载的应用，可按下方步骤从源码构建。[发布页](https://github.com/Je1ghtxyuN/mac-monitor/releases/tag/1.1)提供 SHA-256 校验文件。

## 从源码构建

需要支持 macOS 13 部署目标和 arm64 编译的 Xcode 命令行工具。实测环境为 **10 核基础款 M4 MacBook Air**、macOS 15.7.3、Swift 6.2.3。无需管理员权限或第三方依赖。

```sh
git clone https://github.com/Je1ghtxyuN/mac-monitor.git
cd mac-monitor
./build.sh
open "build/Mac Monitor.app"
```

构建脚本会生成本地临时签名的应用，可复制到「应用程序」文件夹。横线表示数据不可用或还在等待第二次采样。部分数据依赖非公开的 AppleSMC 和 IOReport 接口。应用自动识别逻辑核心、可读探头、风扇、电池和系统数据卷所在的磁盘。台式机没有内置电池时会隐藏电池页。温度不可读时仍会显示系统热压力。组件功耗和频率仅在 Apple 芯片上尝试读取，具体取决于机型和系统版本。

本版本仅支持 Apple 芯片。已在 M4 MacBook Air 上实测，其他芯片、台式机以及 macOS 13、14 尚未实机验证。

## 功能

| 页面 | 用法 |
| --- | --- |
| 总览 | 点选卡片进入详情，使用工具栏暂停采样或打开置顶悬浮窗。 |
| 历史 | 选择指标和 2、15 或 60 分钟范围。点峰值或拖动曲线查看同期处理器占用前五名，使用工具栏导出表格。 |
| 进程 | 按名称或进程号搜索，点击列标题排序，选中进程可复制进程号。 |
| 处理器 | 比较每核负载、活跃频率和各组件的估算功耗。 |
| 内存 | 点选环图或图例查看分项比例，对照内存压力与交换空间。 |
| 温度 | 查看各探头温度、风扇转速及系统热压力。 |
| 电池 | 查看电量、功率、预计剩余时间、循环次数和每日健康度。 |
| 网络 | 对照总传输速率与按进程统计的流量。 |
| 存储 | 查看可用空间、读写速率、硬盘自检状态、寿命用量与累计写入。 |
| 设置 | 选择界面语言、采样模式和刷新间隔，设置温度阈值，回看提醒发生时的负载。 |

## 采样模式

| 模式 | 窗口可见 | 后台 | 进程刷新最短间隔 |
| --- | ---: | ---: | ---: |
| 节能 | 5 秒 | 20 秒 | 10 秒 |
| 均衡（默认） | 2 秒 | 10 秒 | 4 秒 |
| 实时 | 1 秒 | 2 秒 | 1 秒 |

可单独修改窗口可见时的间隔。窗口全部最小化、关闭或被遮挡后自动降频，后台刷新不会快于所选间隔。进程排行在采样时更新，部分系统进程的读数会延迟。降低采样频率可能错过短暂峰值，提醒也会相应延后。暂停可停止定时采样，退出请按 ⌘Q。[查看本机性能对比和复测方法](Docs/Benchmarks.md)。

## 如何理解数据

- **处理器与温度**　总使用率取各逻辑核 Mach 忙碌计数差分的平均值，按系统提供的核心类型标记，未知类型显示序号。温度取已识别且读数有效的同类探头平均值，1.1 纳入的探头可能与 1.0 不同。进程占用由 `libproc` 计数差分计算，首个采样点尚无差值。部分受限进程使用低频 `ps` 读数，单核为 100%。同期活动可帮助排查负载来源，无法直接推算单个进程产生的热量。
- **内存**　应用内存按内部页减去可清除页估算，物理占用还包括有线和压缩内存，剩余部分包括文件缓存等。交换空间位于磁盘。各进程的驻留内存可能包含共享页。
- **功耗与电池**　组件功耗通过 IOReport 能耗差值估算，频率根据活跃档位驻留时间加权。电池端功率取电压与电流乘积的绝对值，容量损耗为 100% 减去 macOS 报告的最大容量。
- **网络与磁盘**　网络总量统计 `en` 接口，仅在网络页选中且窗口可见时使用 `nettop` 采集进程流量，可能包含本地通信。容量取用户目录所在卷。读写速率匹配系统数据卷的第一个物理存储设备，仅在内置设备报告自检数据时显示健康信息。多盘系统不合并统计。
- **提醒**　除 CPU 温度阈值外，还会检测热压力较高或严重、内存紧张、未接电源且电量不高于 15%、磁盘可用空间不足 10 GB。连续相同的提醒会合并。

## 隐私

没有遥测或云服务。最近一小时的指标、各采样点的 CPU 前五名和最多 100 条提醒快照只保留在内存中，退出应用后清空。偏好设置与每日一条的电池健康记录保存在本机。导出的 CSV 含时间戳、指标和最高负载进程的 PID。暂停或睡眠期间不补样，曲线会连接间隔两端。

## 开发

构建后运行 `./test.sh` 可执行不依赖具体机型的测试。可使用下方命令检查本机可用指标。

```sh
"build/Mac Monitor.app/Contents/MacOS/MacMonitor" --check
```

参阅[贡献指南](CONTRIBUTING.md)和 [MIT 许可证](LICENSE)。设计参考了 [Stats](https://github.com/exelban/stats)、[eul](https://github.com/gao-sun/eul)、[Hot](https://github.com/macmade/Hot)、[asitop](https://github.com/tlkh/asitop) 和 [macmon](https://github.com/vladkens/macmon)。硬件资料参考 [SMC 键名表](https://github.com/sebhildebrandt/macos-smc/blob/main/docs/smc-keys.md)和 [IOReport 通道说明](https://github.com/si-software-lab/siliconscope/blob/main/docs/ioreport-channels.md)。
