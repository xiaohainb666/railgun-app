# CVE-2026-99235 — vivo PD2505（iQOO 15）临时 root 工具包

> 本文件同步自引擎仓库 [`xiaohainb666/cve-2026-99235-vivo6.12`](https://github.com/xiaohainb666/cve-2026-99235-vivo6.12) 的 `main`（提交 `54d9f3f`）。App 仓库只内置运行资产（`assets/engine/` 下的 `railgun`、`ksud_bind`、`ksud_from_manager.sh`、脚本、`profiles/` 与 `maps/`）；生成器 `tools/gen_profile.py`、引擎源码 `source/` 与其他文档请到引擎仓库查看。

面向 **vivo PD2505 / iQOO 15（Android 16，kernel 6.12.81，4K 页，原厂 user 版本）** 的
CVE-2026-99235 临时提权实现：以 shell（uid 2000）身份拿到 root 凭据，清掉 vivo 的
`vr` / `hooks_defend` 防护门，然后通过管理器自己的 `ksud` late-load KernelSU LKM。

- 性质：**临时 root**。重启后一切恢复原状；不刷 boot / system / vendor / vbmeta。
- 影响：链会临时修改内核凭据、短暂把 SELinux 置为 permissive、写内核只读数据；
  **失败或竞态可能导致 kernel panic / 重启**。
- 范围：仅用于你自有的设备的安全研究。请自行评估风险并保留可用的旧包。

## 支持的内核 build

| 固件 | `uname -r` | 状态 |
|---|---|---|
| 13.2 | `6.12.81-android16-6-g4b700b5a3cba-abogki597212385-4k` | 支持；84 键 profile 与 `System.map` 已生成，尚未在 13.2 真机运行 |
| 12.9 | `6.12.81-android16-6-g84df9a467c3b-abogki592481371-4k` | 支持；已完成 12.9 真机测试验证 |
| 12.8 | `6.12.81-android16-6-gc3e244f20fca-abogki576505657-4k` | **基线**；84 键 profile 由 12.8 的 `System.map` + `btf.bin` 重新生成；旧包写链已在真机验证，合并版未重跑写链 |

> 本包以 12.8 为基线，同时收录 12.8 / 12.9 / 13.2 三套 84 键 profile 与 `System.map`。`railgun`
> 启动时按运行内核的完整 `uname -r` 精确选择：先显式 `CVE99235_PROFILE`，再
> `profiles/<release>.txt`，最后回退到编译进二进制的 12.8 / 12.9 profile；不匹配或未知 build
> 在写内核前 `exit 78`。12.8 profile 与历史真机地址逐项一致，但合并版没有再次在手机上运行；
> 12.9 已完成真机测试验证；13.2 目前为离线适配（通过随包 `profiles/` 文件选择，尚未真机运行）。
> 首次使用请先按快速开始做只读预检。

其他 build（OTA 后 `uname -r` 变了）**不需要重新编译**：用新 `System.map` + `btf.bin`
生成 `profiles/<release>.txt`，把对应符号表放到 `maps/<release>.map`，并完成
[ADAPTING.md](ADAPTING.md) 第 4 节的人工复核（锚点 delta、`phle_data_off`、
kprobe 哈希、`load_module` 门等不能全部自动推导）。全部 84 个参数键的说明见
[PROFILE.md](https://github.com/xiaohainb666/cve-2026-99235-vivo6.12/blob/main/docs/PROFILE.md)。

## 目录结构

```text
.
├── README.md             本文件
├── CHANGELOG.md          变更记录（含 12.8 / 12.9 真机验证摘要）
├── LICENSE               MPL-2.0
├── docs/
│   ├── DESIGN.md         漏洞链、payload 布局、写原语、Profile 设计
│   ├── ADAPTING.md       换内核 build 的适配指南（含人工复核清单）
│   ├── PROFILE.md        84 个 profile 键的完整参考
│   └── TROUBLESHOOTING.md 日志含义、故障排查、退出码与恢复
├── tools/
│   └── gen_profile.py    从 System.map + btf.bin 生成 build profile（自动做前提检查）
├── profiles/             各 build 的 profile（<release>.txt；含 12.8、12.9 与 13.2）
├── maps/                 各 build 的 System.map（<release>.map；ksud_bind 用）
├── source/               引擎源码（Rust，Cargo 项目）与 ksud_bind.c
│   ├── main.rs           引擎主逻辑（所有内核值来自 Profile）
│   ├── profile.rs        Profile v2：84 个数值键 + release，严格校验
│   ├── Cargo.toml / Cargo.lock
│   └── ksud_bind.c       私有 mount namespace 中执行 ksud 的包装器源码
├── railgun               静态 aarch64 引擎（aarch64-unknown-linux-musl，stripped）
├── ksud_bind             静态 aarch64 包装器（由 source/ksud_bind.c 编译）
├── ksud_from_manager.sh  从已安装管理器的 lib/arm64/ 中取最大的 .so 作为 ksud
├── chain.sh              在 root 窗口内执行 `ksud late-load`
├── run.sh                以 shell（uid 2000）后台启动引擎
├── check_uhid.sh         只读预检 + 只做 KASLR 泄漏（不写内核）
└── SHA256SUMS.txt        运行文件的 SHA-256（railgun/ksud_bind/脚本/profile/map）
```

## 工作原理（摘要）

完整说明见 [DESIGN.md](https://github.com/xiaohainb666/cve-2026-99235-vivo6.12/blob/main/docs/DESIGN.md)。

1. **UAF**：tracefs 的历史触发器 `field_var_hist` 在 6.12.81 中仍是 `{hist_data, cmd}`，
   删除触发器时只用保存的 `hist_data` 指针而不重新查找（6.12.115 才改为 `{file, cmd}` 修复）。
   先在 `power/suspend_resume` 上创建 named hist **H1**，在 `kmem/rss_stat` 上创建带
   `onmatch(...)` 的 hist **H2**。删除 H1 后其 `hist_trigger_data`（`kzalloc(2024)` → `kmalloc-2k`）
   被释放；再删除 H2 时 `unregister_field_var_hists()` 通过悬空指针解引用 H1 的 `event_file`。
2. **重占**：在 H1 释放后用 `/dev/uhid` 的 `UHID_CREATE2` report descriptor
   （`kmemdup(rd_data, 1600, GFP_KERNEL)`，字节可控）喷射重占同一块 `kmalloc-2k`。
   喷射后先用 99163 synth 字符串回读 slot 校验（`verify_slot`），确认 payload 已就位才继续。
3. **8 字节写原语**：payload 伪造 `trace_event_file` / `trace_event_call` / `trace_event_class` /
   `ftrace_event_field` / `tracepoint`，其中 `class->reg` 指向真实的 `trace_event_reg()`（CFI 兼容）。
   删除 H2 触发 `tracepoint_remove_func() → tracepoint_update_call() → __static_call_update()`，
   执行一次受控的 8 字节写：`*(u64 *)tp->static_call_key = tp->iterator`。
4. **KASLR**：先试 `/proc/kallsyms`（`init_task` / `_text`）；不可用时给 `kmem/rss_stat`
   创建 `stacktrace` trigger，从可读的 `per_cpu/*/trace_pipe_raw` 读 `TRACE_STACK` 记录，
   用 profile 中的锚点（`ret_iter`、`ret_mm`、`raw_event_start`）反算 slide，并校验
   2 MiB 对齐、帧落在 `[_text, _etext)`（`text_lo`..`text_hi`）。`CVE99235_MODE=leak` 可单独验证。
5. **写序列**（每次一发，地址/值均来自 profile）：
   - `A`：`ok_to_free_tracepoints = 0`（停放 payload）；
   - `V`：`__tracepoint_sys_exit.funcs = 0`（解除 `vr.ko`）；
   - `E`：`selinux_state.enforcing = 0`（permissive 窗口）；
   - `B` / `C`：`task->real_cred` / `task->cred` 指向 payload 里的假 cred（uid 0 + 全 cap）；
   - `PH`：`hooks_defend .data + phle_data_off = 0`；`NH`：`module_notify_list.head = 0`；
   - 遍历 `kprobe_table` 清掉 `load_module` / `load_module+8` 上 kprobe 的 `pre_handler` /
     `post_handler`，并用 `init_module(垃圾 ELF)` 返回 `ENOEXEC=8` 确认门已开。
6. **late-load 与回收**：`chain` 模式执行 `CVE99235_CMD`（`run.sh` 设为 `sh $D/chain.sh`）：
   `ksud_bind` 在私有 mount namespace 里把 `System.map + slide` 合成的 `/proc/kallsyms` 和
   `kptr_restrict` 虚拟文件 bind 好，再执行 `ksud late-load --allow-shell --kmi android16-6.12`。
   随后从 uid 2000 子进程验证 `/system/bin/su` 可用、恢复原 cred、删除临时 trigger / 合成事件
   并关闭 UHID fd（日志 `RECLAIM=ok`），最后退出。回收分支**不写** `selinux_state`：`ksud
   late-load` 加载 `kernelsu` 后 KSU 自己已把 SELinux 恢复为 Enforcing（12.8 真机日志
   `enforce=0` → `enforce_after=1`）。
   条件不满足时停在 `PARKING`（此时不要 kill，重启即可）。

> **关于 vivo 防护门 / 模块加载部分的来源**：
> - `vr` 门（`__tracepoint_sys_exit.funcs`）和 `module_notify_list.head`（NHLE）：门的机制来自
>   [mlc727/CVE-2026-99490](https://github.com/mlc727/CVE-2026-99490) 的 vivo 适配文档（§3.4）；
>   99490 明确把“推两道门的链接期地址（`VR_LINK`、`NHLE_LINK`）”列为**内核 ELF 离线推导**步骤。
>   本包同样离线取得：内核符号查 `System.map`，结构体偏移查 `btf.bin`（`tracepoint.funcs`、
>   `blocking_notifier_head.head`），由 `gen_profile.py` 自动生成。
> - `PHLE_DATA_OFF=0x308`：`hooks_defend` 模块 `.data` 内的偏移，取值来自 99490 的 PD2505
>   harness（`phle = data + 0x308`），并在本机 12.8 真机日志中验证过。厂商模块不在 boot 分区，
>   **这一项离线无法从 boot 包推导**，本包沿用该值（`gen_profile.py` 不推导，只原样输出
>   `--phle-data-off`，默认 `0x308`）。
> - `load_module` 上的 kprobe 门（清 `pre_handler`/`post_handler`，再用 `init_module(垃圾 ELF)`
>   返回 `ENOEXEC=8` 确认）：**不是上游结论，是 12.8 真机阶段发现的**（logcat `hks-dfd` +
>   `gatewalk` 看到 `kprobe_table` bucket 上的 `load_module` kprobe）；其中的 `load_module`、
>   `kprobe_table` 符号与 `kprobe.*` 偏移仍可离线从 `System.map` / BTF 取得。
>
> 若新固件更新了 `vr` / `hooks_defend` 模块，需要人工复核（见 [ADAPTING.md](ADAPTING.md) §4.3）。

## 快速开始

以下命令以 **shell（uid 2000）** 身份执行（Shizuku 终端或 `adb shell`），不要用普通 App 身份。
建议先安装 **SukiSU Nova 管理器（包名 `com.sukisu.nova`，v3.0.0-r1）**。
`ksud` 不再随包附带，运行时由 `chain.sh` 从已安装管理器的 `lib/arm64/` 目录中取最大的
`.so` 复制为 `$D/ksud`，不再依赖 `librellrckzlc.so` 这类会变化的固定文件名。

### 1. 复制运行文件

运行至少需要以下文件和目录（`source/`、`docs/`、`tools/` 留在电脑上即可）：

```sh
adb shell 'mkdir -p /data/local/tmp/ek99235'
adb push railgun ksud_bind ksud_from_manager.sh chain.sh run.sh check_uhid.sh profiles maps \
         /data/local/tmp/ek99235/
adb shell 'chmod 755 /data/local/tmp/ek99235/railgun \
           /data/local/tmp/ek99235/ksud_bind /data/local/tmp/ek99235/*.sh'
```

`profiles/<release>.txt` 给 `railgun` 选 profile；`maps/<release>.map` 给 `chain.sh` /
`ksud_bind` 合成 kallsyms。不要只拷旧的根目录 `profile.txt` 或 `System.map`：它们已不再随包发布，
而且单一 profile 无法同时覆盖 12.8 和 12.9。`CVE99235_PROFILE` / `CVE99235_SYSTEMMAP` 可分别
显式指定文件。

### 2. 重启到干净状态

重启一次并等系统稳定（1–2 分钟）。不要在已经有 `cc_99235` 残留 trigger 的 boot 上重试。

### 3. 只读预检（不写内核）

```sh
adb shell 'sh /data/local/tmp/ek99235/check_uhid.sh'
```

确认输出里：

- 引擎日志里的 `profile release=... running=... source=...` 与 `uname=` 完全一致；
- `uid=2000`、`/dev/uhid=yes`、`tracefs=yes`、`per_cpu_raw` 可读；
- `source=file:...` 表示用了 `profiles/<release>.txt`，`source=builtin` 表示用了内置的
  12.8 / 12.9 兜底；`profile=` / `system.map=` 显示脚本实际准备的文件；
- 最后一行是 `SLIDE=0x...`（非 0 且 2 MiB 对齐）。

没有 `SLIDE` 或出现 `profile ... error` 就不要继续，先看 [TROUBLESHOOTING.md](https://github.com/xiaohainb666/cve-2026-99235-vivo6.12/blob/main/docs/TROUBLESHOOTING.md)。

### 4. 正式运行

```sh
adb shell 'sh /data/local/tmp/ek99235/run.sh'
adb shell 'tail -f /data/local/tmp/ek99235/run.log'   # 引擎阶段；正常为 RECLAIM=ok，否则 PARKING
adb shell 'cat /data/local/tmp/ek99235/chain.log'     # ksud late-load，应为 RESULT=OK
adb shell 'cat /data/local/tmp/ek99235/DONE'          # 期望：ok
```

`run.sh` 会打印 `profile: auto by uname -r (...)` 与 `system.map: ...`，然后后台启动
`railgun auto 400`，并设置 `CVE99235_MODE=chain`、`CVE99235_SLIDE_FILE=$D/slide`、
`CVE99235_CMD="sh $D/chain.sh"`。`railgun` 会在 `run.log` 开头打印实际选中的
`profile release=... source=...`。

### 5. 成功判据

```sh
adb shell 'grep "^kernelsu " /proc/modules'
adb shell '/system/bin/su -c id'        # uid=0 ... context=u:r:ksu:s0
adb shell getenforce                     # Enforcing
adb shell 'ps -A | grep railgun'         # 可为空（RECLAIM=ok），或仍在（PARKING，勿 kill）
adb shell 'tail -1 /data/local/tmp/ek99235/run.log'  # RECLAIM=ok ... 或 PARKING ...
```

> **如果日志显示 `PARKING`（自动回收失败）：不要 `kill` `railgun`，重启即可清空。**
> 调试时 `CVE99235_NO_RECLAIM=1` 可强制保持旧的 PARKING 行为。
> 详细日志含义与排查见 [TROUBLESHOOTING.md](https://github.com/xiaohainb666/cve-2026-99235-vivo6.12/blob/main/docs/TROUBLESHOOTING.md)。

### 6. 恢复原状

直接 `reboot`。临时 root、内存里的 cred / selinux / tracefs trigger 改动全部消失；
系统回到未 root 状态（`kernelsu` 模块不再加载）。

## Profile 与运行参数

所有随内核 build 变化的地址、锚点、算法常量和 BTF 偏移都在 profile 中（84 个数值键 +
`release`；完整列表和每个键的含义见 [PROFILE.md](https://github.com/xiaohainb666/cve-2026-99235-vivo6.12/blob/main/docs/PROFILE.md)）。
profile 文件支持整行 `#` 注释和行内 `#` 注释；`tools/gen_profile.py` 会在数值后附加说明，
解析器会忽略 `#` 之后的内容。

| 设置 | 行为 |
|---|---|
| `CVE99235_PROFILE=/path/to/profile.txt` | 显式严格模式：84 个数值键**缺一不可**，`release` 必须与运行内核完全一致；错误不回退 |
| 未设置 `CVE99235_PROFILE` | 用 `uname -r` 匹配 `profiles/<release>.txt`（先 exe 目录、再当前目录）；没有匹配文件时回退到编译进二进制的 12.8 / 12.9 profile |
| `CVE99235_PROFILE_DIR=/path` | 只在指定目录查找 `<release>.txt`；找不到直接 `exit 78`，不再查默认目录 |
| `CVE99235_REQUIRE_PROFILE=1` | 禁止编译进二进制的 12.8 / 12.9 兜底；仍允许匹配到文件 |
| `CVE99235_RELEASE=...` | **仅测试**：覆盖用于选择的 `uname -r`（同时影响 profile 与 map） |

选择键是**完整 `uname -r`**，不做 `6.12.81`、`g84df` 之类的子串或 token 猜测：

- `6.12.81-android16-6-gc3e244f20fca-abogki576505657-4k` → 12.8 profile；
- `6.12.81-android16-6-g84df9a467c3b-abogki592481371-4k` → 12.9 profile；
- 其他完整字符串只有在 `profiles/<release>.txt` 存在（或显式指定）时才接受，否则 `exit 78`。

旧的 `CVE99235_IGNORE_RELEASE=1` 旁路已移除；设置它只会得到一条警告，不再跳过 release 校验。
`run.sh` / `check_uhid.sh` 不再强制 `$D/profile.txt`，而是让引擎按上述规则自行选择。

### 模式（`CVE99235_MODE`）

| 模式 | 说明 |
|---|---|
| `chain`（`run.sh` 默认） | 完整链：root → `CVE99235_CMD`（`chain.sh`）→ 验证 KSU su → 自动回收并退出 |
| `cmd` | 只做 root 窗口并执行 `CVE99235_CMD`，不自动回收（缺省为 PARKING 行为，除非命令成功且显式走 chain 逻辑） |
| `leak` | 只做 KASLR 泄漏并打印 `SLIDE=0x…`，不写内核；`check_uhid.sh` 使用 |
| `gatewalk` | 只读遍历 `kprobe_table`，打印 `load_module` / `load_module+8` 上的 kprobe 与桶信息 |
| `root` | 做到 uid 0 并运行 `/system/bin/id` 验证，不加载模块（退出前恢复 cred 与 SELinux） |
| `shell` | 保留假 cred 并 exec `/system/bin/sh`（SELinux 保持 permissive、fds 保持打开） |
| `pagecache` | 辅助实验：用同一写原语 + pipe_buffer 做 page-cache 写（`CVE99235_PW_FILE` / `PW_OFF` / `PW_DATA`） |
| `avcpatch` | 辅助实验：按 `CVE99235_AVC_NODE` / `AVC_V1` / `AVC_V2` 写 `selinux_avc_node` |
| `w8` | 辅助实验：通用一次 8 字节写（`CVE99235_W8_T` + `CVE99235_W8_OFF` = 目标，`CVE99235_W8_V` = 值） |
| `avcaddr` | 辅助计算：由 `CVE99235_AVC_HEAD` 打印 `AVC_ADDR NODE=… T1=… T2=…` |

### 环境变量

| 变量 | 说明 |
|---|---|
| `CVE99235_MODE` | 见上表 |
| `CVE99235_PROFILE` | 显式 build profile 路径（严格校验，优先级最高） |
| `CVE99235_PROFILE_DIR` | 自动查找目录；读取 `<release>.txt` |
| `CVE99235_SYSTEMMAP` | 覆盖 `chain.sh` 使用的符号表路径（默认 `$D/maps/<release>.map`） |
| `CVE99235_RELEASE` | 仅测试：覆盖 `uname -r`，同时影响 profile 与 map 选择 |
| `CVE99235_REQUIRE_PROFILE` | `=1` 时禁止回退到编译进二进制的 12.8 / 12.9 profile |
| `CVE99235_KO` | 旧式直接加载模式的模块路径（默认 `/data/local/tmp/hb-manager-patched.ko`） |
| `CVE99235_NO_RECLAIM=1` | 强制保持旧的 PARKING 行为（不自动回收） |
| `CVE99235_CMD` | `cmd` / `chain` 模式下在 root 窗口内执行的命令（`run.sh` 设为 `sh $D/chain.sh`） |
| `CVE99235_SLIDE_FILE` | 把求得的 slide 写入该文件（`run.sh` 设为 `$D/slide`） |
| `CVE99235_SPRAY` | 每次 prep 预打开的 UHID fd 数量（默认 64，范围 16–512） |
| `CVE99235_PW_FILE` / `PW_OFF` / `PW_DATA` | `pagecache` 模式的自定义目标文件 / 页内偏移（hex）/ 数据（hex） |
| `CVE99235_AVC_NODE` / `AVC_V1` / `AVC_V2` / `AVC_HEAD` | `avcpatch` / `avcaddr` 辅助模式参数 |
| `CVE99235_W8_T` / `W8_OFF` / `W8_V` | `w8` 辅助模式参数 |

`run.sh` 可覆盖的 shell 变量：`D`（测试目录，默认 `/data/local/tmp/ek99235`）、
`MGR`（管理器包名，默认 `com.sukisu.nova`）、`KMI`（默认 `android16-6.12`）。
`run.sh` 会导出实际选中的 `CVE99235_SYSTEMMAP` 给 `chain.sh`；默认按 `uname -r` 选
`maps/<release>.map`，缺失时提示并失败。

## 换内核 build 的适配（不用重编译引擎）

`railgun` 的链逻辑不写死某个 build 的地址；12.8 / 12.9 以完整 profile 内置兜底。
换其他 build 不需要重新编译引擎，但并非所有值都能从 `System.map`/`btf.bin` 自动取得：
先按 [ADAPTING.md](ADAPTING.md) 生成 profile，再人工复核其中列出的锚点 delta、
`phle_data_off`、kprobe 哈希和 `load_module` 门。

```sh
RELEASE=$(uname -r)
# 1) 用新 build 的 System.map + btf.bin 生成 profile，并做漏洞前提检查
python3 tools/gen_profile.py --map System.map --btf btf.bin \
    --release "$RELEASE" --out "profiles/$RELEASE.txt"

# 2) 存放对应的 System.map（chain.sh / ksud_bind 用）
mkdir -p maps profiles
cp System.map "maps/$RELEASE.map"

# 3) 把 profiles/ 和 maps/ 一起同步到手机上的运行目录（railgun / ksud_bind / 脚本不用动；
#    ksud 每次从已安装管理器获取）
```

`gen_profile.py` 会在生成前检查：`field_var_hist` 仍为 `{hist_data, cmd}` 且大小 `0x10`、
`hist_trigger_data` 仍落 `kmalloc-2k`、每个伪造对象的字段都落在自己的 payload 区域内
（`base + offset + 8`，并拒绝伪造 cred 与伪造 tracepoint 重叠）；不满足时以退出码 4 拒绝
（`--force` 可强行写，但不要用于真机）。它不推导、只原样输出 `phle_data_off`
（`--phle-data-off`，默认 `0x308`）。

## 失败与恢复

| 现象 | 含义 / 处理 |
|---|---|
| `auto slide failed` | KASLR 泄漏失败（`/proc/kallsyms` 与 stacktrace 都不可用，或锚点不对）。重启后再试；先跑 `check_uhid.sh`。 |
| `profile ...` 报错 / 退出码 78 | 没有匹配的 profile、缺字段、格式错、`release` 与运行内核不一致或无法读取——在写内核前就拒绝了。检查 `uname -r`、`profiles/<release>.txt` 和 `CVE99235_PROFILE`/`CVE99235_PROFILE_DIR`。 |
| `missing System.map for ...`（`run.sh` 退出 1） | `maps/<release>.map` 缺失，或 `CVE99235_SYSTEMMAP` 指向错误文件。放入匹配 map 后重试。 |
| `round … verify` 全 0 / `slot not verified` / `POISONED` | kmalloc-2k 重占竞态未命中。本次 boot 已污染，**重启后再试**。 |
| `no UHID fd` | 不是以 uid 2000 的 shell 运行，或 `/dev/uhid` 权限变化。 |
| `RESULT=FAIL module_not_loaded` | 模块被拦。看 `chain.log` / `dmesg`；确认 `vr` / `hooks_defend` 状态与 kprobe 门日志。 |
| `Cannot parse kallsyms` | `ksud_bind` 没生效或 mount namespace 失败；确认 `chain.log` 里有 `slide=0x…` 和 `namespace ready`。 |
| `init_module ... EPERM` 且 logcat 有 `hks-dfd` | `load_module` 的厂商 kprobe 还在；确认日志有 `kprobe gate: cleared N load_module handler(s)` 且 gate probe 的 errno 为 8。 |
| `RECLAIM=ok ...` | 正常回收：原 cred 已恢复、UHID fd 已关闭，KSU 仍提供 root；SELinux enforcing 由 KSU late-load 恢复。 |
| `reclaim: KSU su not ready` / `credential restore failed` / `PARKING` | 回收条件未满足，引擎停在 PARKING；**不要 kill**，重启后再试。 |
| 设备重启 / 卡死 | 链的已知风险；重启后先用 `check_uhid.sh` 确认干净状态。 |

要恢复原状直接重启。**不要 `kill` 处于 `PARKING` 的 `railgun`，也不要删除 `/data/local/tmp/ek99235/ksud`。**
更详细的日志行说明、退出码和排查步骤见 [TROUBLESHOOTING.md](https://github.com/xiaohainb666/cve-2026-99235-vivo6.12/blob/main/docs/TROUBLESHOOTING.md)。

## 从源码构建

需要 Rust stable 与 `aarch64-unknown-linux-musl` 目标：

```sh
rustup target add aarch64-unknown-linux-musl
cd source
cargo test                                   # 10 个单元测试（含双版本内置 profile 与选档）
CARGO_TARGET_AARCH64_UNKNOWN_LINUX_MUSL_LINKER=rust-lld \
RUSTFLAGS='-C target-feature=+crt-static' \
    cargo build --release --target aarch64-unknown-linux-musl
# 产物：source/target/aarch64-unknown-linux-musl/release/railgun（静态、stripped）
cp target/aarch64-unknown-linux-musl/release/railgun ../railgun
```

`ksud_bind` 由 `source/ksud_bind.c` 编译（aarch64 交叉工具链）：

```sh
aarch64-linux-musl-gcc -O2 -static -s -o ksud_bind source/ksud_bind.c
```

自检生成的 profile 与包内存档一致（`btf.bin` 必须与 release 对应）：

```sh
python3 tools/gen_profile.py --map maps/<release>.map --btf <对应 build 的 btf.bin> \
    --release <release> | diff - "profiles/<release>.txt"
```

> 仅当你需要改 payload 布局、链逻辑，或要把新 build 设为内置兜底时才需要重编译。
> `railgun` 编译时会用 `include_str!` 把 `profiles/` 下的 12.8 / 12.9 profile 嵌入二进制，
> 因此构建时必须保留包根目录的 `profiles/`；只修改 profile 文件则无需重编译，运行时会优先读文件。
> 仓库里的 `railgun` 二进制与 `source/` 必须来自同一次构建。

## 安全与风险提示

- 这是一条**内核写链**：写错地址或竞态失败可能导致 kernel panic / 重启；测试前保留可用旧包。
- 过程中会短暂将 SELinux 置为 permissive，并把当前 shell 进程的 cred 替换为假 cred；
  正常回收会恢复原 cred、关闭 UHID fd 并退出；SELinux enforcing 由 `kernelsu` late-load
  完成后 KSU 恢复。失败时会停在 `PARKING`。
- **不要在 `PARKING` 时 kill 进程**：持有假 cred 的 UHID 对象需要保持存活，重启才会清空。
- 临时 root 只在本次开机有效；重启即恢复未 root 状态，OEM 分区未改动。
- 非官方 / 非授权设备请勿使用；使用造成的一切后果由使用者自负。

## 真机验证记录

- **12.8**（2026-12-19，真机已验证）：只读预检、KASLR 泄漏（`slide=0x1f1ee00000` 首次实测）、
  完整写链（含 `vr` / PHLE / NHLE / `load_module` kprobe handler）、`ksud late-load` 加载
  `kernelsu`、`/system/bin/su -c id` 得到 `uid=0 ... context=u:r:ksu:s0`。该次日志中 reclaim 的
  uid-drop 检查返回 `Operation not permitted`，railgun 停在 `PARKING`；`ksud late-load` 完成后
  KSU 已把 SELinux 恢复为 `Enforcing`（`enforce=0` → `enforce_after=1`），`getenforce` 验证通过。
  细节见 [CHANGELOG.md](https://github.com/xiaohainb666/cve-2026-99235-vivo6.12/blob/main/CHANGELOG.md#128---2026-12-19)。
- **12.9**（真机已验证）：已在 12.9 真机测试成功，确认 12.9 的 84 键 profile 与完整链可用。
  离线核对项：`btf.bin` 显示 `field_var_hist` 仍为 `{hist_data, cmd}`、
  `hist_trigger_data` 仍为 `0x7e8`；`kconfig.txt` 与 12.8 逐字节相同；`_text` / `_etext` 未变；
  BTF 结构偏移全部一致；kprobe 哈希规则在 `register_kprobe` 反汇编中核实为
  `(addr * 0x61c8864680b583eb) >> 58`。按 12.9 `System.map` 重取了 `trace_event_reg`、
  `ok_to_free_tracepoints`、`selinux_state`、`load_module`、`kprobe_table`、`__tracepoint_sys_exit`
  和三个 KASLR 锚点。
- **13.2**（仅离线）：由 13.2 boot 包生成 84 键 profile 与匹配 `System.map`；锚点 delta
  （`+0x54` / `+0x64`）与 kprobe 哈希常量已复核，`phle_data_off` 沿用 `0x308`；
  **尚未在 13.2 真机上运行。**
- **合并版自检（2026-12-23，仅远程沙箱，未在手机运行）**：12.8 / 12.9 两套 84 键 profile
  均由各自 `System.map` + `btf.bin` 生成/校验，9 个地址键不同、63 个 BTF 偏移与算法常量一致；
  `cargo test` 10 项通过；qemu 以 uid 2000、`CVE99235_MODE=leak` 验证了 12.8 与 12.9 的自动
  profile 选择（只读，不写内核）。该次为远程沙箱自检，不替代真机验证；12.9 真机验证结果见上。

## 致谢与许可

- 基于 Aoki-Shinshi / ExtractKit 的公开 CVE-2026-99235 测试框架（MPL-2.0）改写；
  许可证见 [LICENSE](https://github.com/xiaohainb666/cve-2026-99235-vivo6.12/blob/main/LICENSE) 与 `source/LICENSES/MPL-2.0.txt`。
- 运行时从已安装管理器获取的 `ksud`（如 SukiSU Nova v3.0.0-r1）需内嵌 LKM KMI `android16-6.12`。
- vivo 门机制参考 [mlc727/CVE-2026-99490](https://github.com/mlc727/CVE-2026-99490)。
- 本仓库仅用于自有设备的安全研究与学习，不提供任何担保；使用造成的一切后果由使用者自负。
