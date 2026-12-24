# iQOO 15（PD2505）CVE-2026-99235 临时提权包

目标：`6.12.81-android16-6-gc3e244f20fca-abogki576505657-4k`（4K 页，原厂 user 版本）。
性质：**临时 root**（late-load KernelSU LKM），重启后消失。链会改内核凭据、短暂将 SELinux
置为 permissive、清 vivo 防护门并加载内核模块；**错误或竞态失败可能导致 panic/重启**。
仅用于你自己的设备。

## 文件

| 文件 | 用途 |
|---|---|
| `railgun` | 静态 aarch64 引擎（原 `cve99235`，现已改名；musl，无动态依赖） |
| `ksud_from_manager.sh` | 从已安装管理器的 `lib/arm64/` 目录中选最大的 `.so` 复制为 `ksud`，不依赖固定库名 |
| `ksud_bind` | 在私有 mount namespace 中把合成 `/proc/kallsyms` 和可写 `kptr_restrict` 绑定后执行 ksud |
| `System.map` | 本机 vmlinux 链接符号表，`ksud_bind` 用 `System.map + slide` 生成运行时 kallsyms |
| `chain.sh` | 在引擎的 root 窗口内执行 `ksud late-load`；模块加载成功后立即判成功，不再等待 su |
| `run.sh` | 以 shell（uid 2000）后台启动引擎 |
| `check_uhid.sh` | 只读预检 + 只做 KASLR 泄漏（不写内核） |
| `profile-6.12.81.txt` | 当前 build 的符号、偏移和锚点记录；默认值已编译进 `railgun`，外部 profile 需用 `CVE99235_PROFILE` 指定 |
| `ADAPTING.md` | 换内核 build 后的适配指南：所需文件、重标定步骤、要改的常量和停止条件 |

## 换内核 build 后的适配

本包的所有地址、KASLR 锚点和 BTF 偏移只对
`6.12.81-android16-6-gc3e244f20fca-abogki576505657-4k` 有效。`uname -r` 变了（例如 OTA
更新内核）之后，**不要直接运行旧的 `railgun`**。完整步骤、需要准备的文件以及要改的
`source/profile.rs` / `source/main.rs` 常量见 [ADAPTING.md](ADAPTING.md)。

同一 build 重启后不需要改包，重新执行 `check_uhid.sh` 和 `run.sh` 即可。适配工作只涉及
离线重标定、重编译和 `/data` 下的文件替换，不刷 boot/system/vbmeta。

## 关键结论

- **漏洞确实还在**：原始 `bootimg-package` 的 `btf.bin` 里 `struct field_var_hist` 仍为
  `{hist_data, cmd}`。6.12.115 的修复把它改成 `{file, cmd}`；本机 6.12.81 没有该修复。
- **链接基址是 `0xffffffc080000000`**：4K 页 / VA_BITS=39 / `MODULES_VSIZE=2G`。
  用机器上已观测到的运行时 kallsyms 反算，slide 是 2MB 对齐的（本次 boot 为
  `0x1f1ee00000`）。
  因此 `System.map` 里的地址可直接作为 profile 的链接地址，不能套用 5.15/6.6 的
  `0xffffffc008...`。
- **AF_UNIX 喷射换成了 UHID 喷射**：`hist_trigger_data` 是
  `kzalloc(2024, GFP_KERNEL)`，落在普通 `kmalloc-2k`。这台 vivo 上 AF_UNIX skb 数据
  和 SysV `msg_msg` 不落进同一 cache（计费/桶分离）。改成对 `/dev/uhid` 写
  `UHID_CREATE2`，内核 `uhid_dev_create2()` 用 `kmemdup(rd_data, 1600, GFP_KERNEL)`
  分配，正好是同一个普通 `kmalloc-2k`，且字节完全可控。
- **KASLR**：`auto` 先试 `/proc/kallsyms`，失败后走 `rss_stat` 的 `stacktrace` 触发器和
  `per_cpu/*/trace_pipe_raw`，锚点已按本内核重标定（见 profile 文件）。
- **vivo 防护处理**：
  1. `__tracepoint_sys_exit.funcs`（链接地址 `0xffffffc08281c8c8`）写 0，解除 `vr.ko`
     对 uid 0 进程的检查；
  2. cred 换成假 cred（uid 0 + 全 cap）后解析 `hooks_defend .data`：
     `kptr_restrict=2` 时 sysfs 的 `sections/.data` 会返回 0，所以优先用
     `kprobe_events` 在 `module_sect_read` 上取第三参数 `battr`，`battr+0x48`
     即 `.data` 地址；失败才回退直接读 sysfs。然后把 `.data + 0x308`（PHLE）写 0；
  3. 把 `module_notify_list + 0x40`（NHLE）写 0；
  4. `hooks_defend` 还在 `load_module` 上注册了一个 kprobe（`pre_handler` 非 0），
     `init_module` 会被它直接拒成 EPERM。引擎遍历 `kprobe_table` 的
     `load_module` / `load_module+8` 桶，找到节点后把 `pre_handler`/`post_handler`
     写 0；随后用 `init_module(垃圾 ELF)` 探测门是否打开（应返回 `ENOEXEC=8`）；
  5. 管理器 `ksud` 的 `ksuinit` 装载器需要真实 `/proc/kallsyms` 地址，会先写
     `/proc/sys/kernel/kptr_restrict`；这台机器上该 sysctl 写入返回 EPERM，
     `/proc/kallsyms` 又被 `kptr_restrict=2` 清零（root 也看不到）。因此
     `ksud_bind` 用 `System.map + slide` 生成运行时 kallsyms，在私有 mount
     namespace 里 bind 到 `/proc/kallsyms`，并 bind 一个可写的
     `/proc/sys/kernel/kptr_restrict` 虚拟文件；
  6. 再执行管理器自己的
     `ksud late-load --allow-shell --kmi android16-6.12 --package-name com.sukisu.nova`。
- **回收**：写 B（`task->real_cred`）的 fake cred 住在那次 UHID 的 `rd_data` 里。
  链完成后，引擎先让一个 uid 2000 的子进程验证 `/system/bin/su -c id` 可用；通过后用
  现有写原语把 `task->real_cred`/`task->cred` 恢复成原 cred，删除 synthetic event，
  关闭 UHID fd 并退出，日志为 `RECLAIM=ok`，KSU 的 root 继续可用。只有 KSU su 未就绪
  或 cred 恢复失败时才进入 `PARKING`；此时**不能 kill**，重启清空。
  调试时可设 `CVE99235_NO_RECLAIM=1` 强制保持旧的 PARKING 行为。

## 使用

1. 管理器 APK（若尚未安装）：从原始 `bootimg-package.tar.gz` 的
   `bootimg-package/extras/SukiSU_Nova_v3.0.0-r1_35192-arm64-v8a-release.apk` 安装；
   当前设备已安装即可。`ksud` 不再随包附带，运行时由 `ksud_from_manager.sh` 从管理器获取。
2. **重启一次**，等系统稳定（1–2 分钟）。不要在已经有 `cc_99235` 残留 trigger 的
   boot 上重试。
3. 以 **shell（uid 2000）** 身份（Shizuku 终端或 `adb shell`）执行：

   ```sh
   mkdir -p /data/local/tmp/ek99235
   cp /sdcard/Download/DSH-Go/ek99235-pd2505/* /data/local/tmp/ek99235/
   chmod 755 /data/local/tmp/ek99235/railgun \
              /data/local/tmp/ek99235/ksud_bind \
              /data/local/tmp/ek99235/*.sh
   sh /data/local/tmp/ek99235/check_uhid.sh
   ```

   `check_uhid.sh` 会打印 `uname`、`/dev/uhid`、tracefs、`kptr_restrict`、模块状态，
   并跑一次只读的 `SLIDE=0x…` 泄漏。确认 `SLIDE=` 有值后再继续。

4. 正式执行：

   ```sh
   sh /data/local/tmp/ek99235/run.sh
   ```

   然后在 `/data/local/tmp/ek99235/run.log` 看引擎阶段，在 `chain.log` 看 late-load：

   ```sh
   tail -f /data/local/tmp/ek99235/run.log
   cat /data/local/tmp/ek99235/chain.log
   cat /data/local/tmp/ek99235/DONE        # 期望：ok
   ```

   `run.sh` 用 `setsid` 启动，Shizuku 的 shell 命令返回后引擎仍会继续运行；
   正常回收成功后它会自行退出。
   正常回收时 `run.log` 末尾应出现 `RECLAIM=ok ...`，`ps` 中不再有 `railgun`；
   若停留在 `PARKING`，按下面的失败表处理。

5. 成功判据：

   ```sh
   grep '^kernelsu ' /proc/modules
   /system/bin/su -c id                    # uid=0 ... context=u:r:ksu:s0
   getenforce                               # 期望 Enforcing
   ```

   SukiSU Nova v3.0.0 不再创建 `/data/adb/ksu/bin/su`；root 通过
   `/system/bin/su`（su_compat）或 `ksud debug su` 提供，不需要软链接。

   打开 SukiSU Nova，确认管理器显示已加载并给需要的应用授权。

## 失败与恢复

| 现象 | 含义 / 处理 |
|---|---|
| `auto slide failed` | `/proc/kallsyms` 与 stacktrace 泄漏都失败。重启后再试；若 `trace_pipe_raw` 不可读，本包没有 fallback KASLR。 |
| `round … verify` 全 0 / `slot not verified` | kmalloc-2k 重占竞态未命中。本次 boot 已污染，**重启后再试**。 |
| `no UHID fd` | shell 打不开 `/dev/uhid`，确认是以 uid 2000 的 shell 运行，不是普通 App。 |
| `RESULT=FAIL module_not_loaded` | 模块被拦：看 `chain.log` / `dmesg`；确认 `vr`/`hooks_defend` 模块状态。 |
| `Cannot parse kallsyms` | `ksud_bind` 没生效或 mount namespace 创建失败；确认 `chain.log` 里有 `slide=0x…`、`kallsyms: N symbols` 和 `namespace ready`。 |
| `init_module ... EPERM` 且 logcat 有 `hks-dfd` | `load_module` 的 vendor kprobe 还在；确认引擎日志有 `kprobe gate: cleared N load_module handler(s)`，gate probe 的 errno 应为 8（ENOEXEC）。 |
| `RESULT=PARTIAL module_loaded_su_not_ready` | 旧版 chain 在等 `/data/adb/ksu/bin/su`；当前 chain 已去掉这个等待，以 `kernelsu` 加载为成功。 |
| `RECLAIM=ok ...` | 正常回收：fake cred 已无 task 引用，UHID fd 已关闭，KSU 仍提供 root。`ps` 中应不再有 `railgun`。 |
| 日志出现 `reclaim: KSU su not ready`、`reclaim: credential restore failed` 或 `PARKING` | 回收的安全条件未满足，引擎继续 PARKING；**不要 kill**，重启后再试。 |
| 设备重启/卡死 | 链的已知风险；重启后重来，先用 `check_uhid.sh` 确认干净状态。 |

**只有在日志显示 `PARKING`（回收失败）时才需要保留；不要 `kill` 处于 `PARKING` 的 `railgun` 进程，也不要删除 `/data/local/tmp/ek99235/ksud`。**
需要恢复原状直接重启。

## 说明

本包是基于公开的 CVE-2026-99235 测试框架（Aoki-Shinshi / ExtractKit，MPL-2.0）改写，
最终产物只以你提供的 `bootimg-package.tar.gz` 与 SukiSU Nova APK 作为输入（内核符号/BTF/
管理器）；对设备的持久改动只在 `/data` 用户数据区（管理器/脚本/日志），
不写系统分区或 boot。离线已完成：
- System.map/vmlinux 基址核对（用运行时 kallsyms 反算 slide 验证）；
- BTF 结构偏移提取；
- 漏洞存在性核对（`field_var_hist` 仍是旧布局）；
- 静态编译与脚本 dry-run。

## 真机进展（2026-12-19）

- 只读预检通过：uid 2000、`/dev/uhid` 660、`trace_pipe_raw` 可读、`vr`/`hooks_defend` 已加载。
- KASLR 泄漏成功（第一次实测 `slide=0x1f1ee00000`）。
- 99235 写链（含 `vr`/PHLE/NHLE 和 `load_module` kprobe handler）全部一次命中：`root uid=0`，
  `kprobe module_sect_read` 成功读到 `hooks_defend .data`。
- 管理器 late-load 第一次失败：管理器提供的 ksud v3.0.0 `ksuinit` 报
  `Cannot parse kallsyms: EPERM`，原因是 `kptr_restrict=2` 与 sysctl 写受限。
  增加 `System.map` + `ksud_bind` 后，第二次运行已经能解析符号并真正调用
  `init_module`。
- 第二次 `init_module` 仍被拒：logcat 显示 `hks-dfd: phlm num--=1011,19801,ksud`；
  `gatewalk` 证实 `kprobe_table` 的 bucket 42 上有 `load_module` kprobe
  （node `0xffffff8824830000`，`pre_handler=0xffffffdf9f3c4bdc`）。
  引擎随后加入清除该 pre/post handler 的 `kprobe` 门逻辑。
- **第三次干净 boot（2026-12-19 04:19）成功**：
  - KASLR `slide=0x1253000000`；
  - `kprobe gate: cleared 1 load_module handler(s)`；
  - `gate probe init_module(junk): rc=-1 errno=8`（ENOEXEC，门已打开）；
  - `ksud_bind` 生成 133659 条 kallsyms，`namespace ready`；
  - `ksud late-load` 1 秒内加载 `kernelsu`，`ksud debug info`：
    version 35192 / uapi 7 / features 0x2714 / `lkm: true` / `runtime_mode: late-load`；
  - `/system/bin/su -c id` => `uid=0 ... context=u:r:ksu:s0`；`getenforce` => `Enforcing`。
- 旧 chain 曾因等待 `/data/adb/ksu/bin/su` 写出 `RESULT=PARTIAL`；该等待已删除，
  现在模块出现即 `RESULT=OK`，不再创建 su 软链接。
- 后续修改（2026-12-19）：引擎改名为 `railgun`，并增加自动回收
  （KSU su 验证 → 恢复原 cred → 关闭 UHID fd → 退出）。自动回收路径尚未在干净 boot
  上实测；首次运行请以 `run.log` 里的 `RECLAIM=ok` / `PARKING` 为准。
  需要临时保持旧的 PARKING 行为时可设 `CVE99235_NO_RECLAIM=1`。
