# 换内核 build 后的适配指南

> 本文件同步自引擎仓库 [`xiaohainb666/cve-2026-99235-vivo6.12`](https://github.com/xiaohainb666/cve-2026-99235-vivo6.12) 的 `main`（提交 `54d9f3f`）。App 仓库只内置运行资产（`assets/engine/` 下的 `railgun`、`ksud_bind`、`ksud_from_manager.sh`、脚本、`profiles/` 与 `maps/`）；生成器 `tools/gen_profile.py`、引擎源码 `source/` 与其他文档请到引擎仓库查看。

本指南说明：当 `uname -r` 不再是随包的 12.8 / 12.9 / 13.2 三个 build 时，怎样把本包适配到新的
内核 build。已支持的 build 会由引擎按完整 `uname -r` 自动选档，不需要按本文改文件。

> **从 profile v2 起，换同代 build 不再需要重新编译。** 所有随 build 变化的地址、锚点、
> 算法常量和 BTF 结构偏移都在 `profiles/<release>.txt` 里（由 `tools/gen_profile.py` 生成）。
> 适配流程 = 放入匹配的 `maps/<release>.map` + 重新生成 `profiles/<release>.txt` +
> 完成第 4 节人工复核，然后真机预检。
> 84 个键的逐项含义、12.8 / 12.9 差异与来源见 [PROFILE.md](https://github.com/xiaohainb666/cve-2026-99235-vivo6.12/blob/main/docs/PROFILE.md)；
> 日志含义、退出码和失败排查见 [TROUBLESHOOTING.md](https://github.com/xiaohainb666/cve-2026-99235-vivo6.12/blob/main/docs/TROUBLESHOOTING.md)。

> **vivo 防护门 / 模块加载部分的来源与可推导性**（详见第 4.3 节）：
> - `vr` 门（`__tracepoint_sys_exit.funcs`）与 NHLE 门（`module_notify_list + head`）：机制来自
>   `mlc727/CVE-2026-99490`；其**链接期地址可离线推导**（`System.map` 符号 + BTF 结构偏移），
>   `gen_profile.py` 自动生成；
> - `PHLE_DATA_OFF=0x308`：`hooks_defend` 模块内部偏移，来自 99490 PD2505 harness 并在 12.8
>   真机验证；厂商模块不在 boot 分区，**无法从 boot 包推导**，只能沿用；
> - `load_module` kprobe 门：12.8 真机阶段发现并验证（`gatewalk` + `init_module(垃圾 ELF)`）；
>   其中内核符号与 `kprobe.*` 偏移可离线取得。

---

## 0. 先判断：换了 build 之后，什么时候能继续

| 情况 | 能否继续 | 处理 |
|---|---|---|
| `uname -r` 完全相同 | 不需要适配 | 重启后重跑 `check_uhid.sh`、`run.sh` |
| `uname -r` 变了，仍是同设备 6.12.x / 同 KMI `android16-6.12` | 是 | 按第 1–5 节：生成 profile、放入匹配 map → 真机预检 |
| kernel 主版本或 KMI 变了 | 不是改偏移能解决 | 先找对应 KMI 的 SukiSU Nova / `ksud`；改 `KMI=`（必要时 `MGR=`） |
| 新内核已合入 CVE-2026-99235 修复，或 `field_var_hist` 布局变了 | **停止** | 这条 tracefs hist 链不存在，不能靠改地址继续（`gen_profile.py` 会以退出码 4 拒绝） |
| 关键 kconfig 变了（`CONFIG_MODULE_SIG_FORCE=y`、`CONFIG_RANDOM_KMALLOC_CACHES=y`、缺 UHID/TRACING/KPROBES 等） | **先停，重新评估** | 见第 2.2 节 |
| 新固件更新了 `vr` / `hooks_defend` 模块 | 需要人工复核 | `vr` / NHLE 地址可随符号离线重定位，但 `PHLE_DATA_OFF` 无法离线推导；没有新模块资料不要猜它的值 |
| 想改 payload 布局 / 链逻辑，或想把某 build 设为内置兜底 | 需要改代码 | 见第 7 节 |

```text
新内核文件 → 检查漏洞前提/kconfig（gen_profile.py 自动做大部分）
→ 生成 profiles/<release>.txt、放入 maps/<release>.map
→ check_uhid.sh 的 SLIDE 通过 → run.sh / 真机日志
```

---

## 1. 新内核侧需要准备的文件

最方便的是拿到和该 build 对应的 `bootimg-package`（含 `vmlinux` / `System.map` / `btf.bin` /
`kconfig.txt`）。至少需要：

| 文件 | 用途 | 从哪里来 |
|---|---|---|
| `System.map` | 查全部链接期符号；最终要放进手机的 `maps/<release>.map` 给 `ksud_bind` 用 | `nm -n vmlinux > System.map`，或固件包直接提供 |
| `btf.bin`（或带 BTF 的 `Image`） | 抽结构体偏移；核对 `field_var_hist` / `hist_trigger_data` 前提 | `vmlinux` 的 `.BTF`，或 `Image` 中 magic `0xeb9f` 的段 |
| `vmlinux`（未 strip，带 `.symtab`） | 反汇编核对 KASLR 锚点的函数内偏移（`+0x54` / `+0x64`），以及 `register_kprobe` 哈希 | 匹配 build 的固件 / 内核 ELF |
| `kconfig.txt` | 检查链依赖的内核配置（第 2.2 节） | `Image` 内嵌 IKCONFIG 解压，或匹配 build 的 config |

说明：

- `gen_profile.py` 的 `--btf` 既接受纯 `btf.bin`，也接受包含 BTF 的完整 `Image`。
- 只有 `Image` 而没 `vmlinux` / `System.map` 时，必须先用匹配工具从内嵌 kallsyms 重建符号表，
  不能拿别的 build 的 `System.map` 替代。
- `vr.ko` / `hooks_defend.ko` 不在 boot 分区，一般拿不到；它们属于第 4 节的人工复核项。

---

## 2. 检查新内核是否还能走这条链

`tools/gen_profile.py` 会自动做 2.1 的 BTF 前提检查；2.2 / 2.3 需要你自己看。

### 2.1 漏洞前提（脚本自动检查）

```sh
RELEASE=$(uname -r)
python3 tools/gen_profile.py --map System.map --btf btf.bin --release "$RELEASE" \
    --out "profiles/$RELEASE.txt"
```

出现以下任一情况，脚本报 `error:` 并以退出码 **4** 拒绝生成：

- `field_var_hist` 不再是 `{hist_data, cmd}`（size `0x10`）。6.12.115 的修复把它改成
  `{file, cmd}`；厂商回移该修复也算。→ **停止**，UAF 前提不存在。
- `hist_trigger_data` 大小不再落 `kmalloc-2k`（`1024 < size <= 2048`；当前 `0x7e8`）。
  UHID 1600 字节重占需要重新设计，不能只改偏移。
- 伪造对象的字段写入（`base + offset + 8`；`hist_trigger_data` / `trace_event_file` /
  `trace_event_call` / `trace_event_class` / `ftrace_event_field` / `tracepoint_func` /
  `tracepoint` / `cred`）超出自己的 payload 区域，或伪造 cred 与伪造 tracepoint 重叠。

BTF 只是第一道检查。如果能拿到匹配 build 的 `trace_events_hist.c`，还应确认
`unregister_field_var_hists()` / `del_hist_triggers()` 的释放与悬空引用路径没被改掉。

### 2.2 kconfig 基线

当前链依赖的配置（12.8 / 12.9 的 `kconfig.txt` 逐字节相同）：

```text
CONFIG_MODULES=y
CONFIG_MODVERSIONS=y
# CONFIG_MODULE_SIG_FORCE is not set
CONFIG_KALLSYMS=y
CONFIG_KALLSYMS_ALL=y
CONFIG_RANDOMIZE_BASE=y
CONFIG_ARM64_4K_PAGES=y
CONFIG_ARM64_VA_BITS_39=y
CONFIG_UHID=y
CONFIG_TRACING=y
CONFIG_FTRACE=y
CONFIG_HIST_TRIGGERS=y
CONFIG_KPROBES=y
CONFIG_KPROBE_EVENTS=y
CONFIG_SECURITY_SELINUX=y
CONFIG_MEMCG=y
CONFIG_SLAB_BUCKETS=y
# CONFIG_RANDOM_KMALLOC_CACHES is not set
CONFIG_INIT_ON_ALLOC_DEFAULT_ON=y
CONFIG_CFI_CLANG=y
```

重点：

- `CONFIG_MODULE_SIG_FORCE=y`：late-load 会被强制签名拦截，本方案不再适用；
- `CONFIG_RANDOM_KMALLOC_CACHES=y`：kmalloc cache 随机化会削弱 UHID 与 hist 的复用，需先验证；
- 缺 `CONFIG_UHID` / `CONFIG_HIST_TRIGGERS` / `CONFIG_KPROBES` / `CONFIG_KPROBE_EVENTS`：
  对应的喷射、tracefs 链或 PHLE 泄漏不可用；
- `CONFIG_CFI_CLANG` 或厂商 CFI 方案变化时，重新确认伪造的 `trace_event_call` 调用
  `trace_event_reg` 仍能通过 CFI 检查。

### 2.3 KMI 与模块

`chain.sh` 默认执行 `ksud_bind … ksud late-load --allow-shell --kmi android16-6.12 --package-name com.sukisu.nova`。
当前包不附带 `ksud`：`chain.sh` 每次调用 `ksud_from_manager.sh`，从已安装管理器的
`lib/arm64/` 目录选择最大的 `.so` 作为 `ksud`，不依赖固定库名。管理器内嵌模块的 KMI
需要为 `android16-6.12`。
同一 KMI 内通常可继续用；KMI 或模块签名策略变了，必须换对应 KMI 的管理器（其 `ksud`）并改
`run.sh` / `chain.sh` 里的 `KMI`（必要时 `MGR`）。不要用强制加载绕过 KMI 不匹配。

---

## 3. 生成 profile

```sh
python3 tools/gen_profile.py \
    --map System.map \
    --btf btf.bin \
    --release "$(uname -r)" \
    --out "profiles/$(uname -r).txt"
```

常用选项（一般不用改）：

| 选项 | 默认 | 说明 |
|---|---|---|
| `--phle-data-off` | `0x308` | `hooks_defend` 的 PHLE 偏移；**沿用原项目值，离线无法推导** |
| `--ret-iter-delta` | `0x54` | `ret_iter = __traceiter_rss_stat + delta`（见第 4.1 节核对） |
| `--ret-mm-delta` | `0x64` | `ret_mm = mm_trace_rss_stat + delta`（见第 4.1 节核对） |
| `--kprobe-hash-mul` / `--kprobe-hash-shift` | `0x61c8864680b583eb` / `58` | kprobe 桶哈希；当前 6.12 为 64 桶 |
| `--cap-last-cap` | `40` | `capfull = (1 << (cap_last_cap + 1)) - 1`；与 `cat /proc/sys/kernel/cap_last_cap` 对照 |
| `--token` | 从 release 的 `-g<sha>` 提取 | 仅记录用 |
| `--force` | 关 | 前提检查失败时仍写出 profile；**不要用于真机** |

生成的 profile（84 个数值键）分组：

| 组 | 键 | 来源 |
|---|---|---|
| 版本 | `release`、`token` | `--release`（必须与 `uname -r` 完全一致） |
| tracefs 写链 7 符号 | `trace_event_reg`、`global_trace`、`named_triggers`、`trigger_hist_cmd`、`init_task`、`ok_to_free_tracepoints`、`selinux_state` | `System.map` |
| vivo 门 / 模块加载 | `sys_exit_funcs`（`__tracepoint_sys_exit + tracepoint.funcs`）、`module_notify_head`（`module_notify_list + blocking_notifier_head.head`）、`load_module`、`kprobe_table`、`phle_data_off` | 符号来自 `System.map`、结构偏移来自 BTF；`vr` / NHLE 机制来自 99490，`load_module` 门为 12.8 真机发现，`phle_data_off` 无法离线推导、沿用 99490/12.8 值 |
| KASLR 锚点 / 文本范围 | `ret_iter`、`ret_mm`、`raw_event_start`、`text_link`、`text_lo`（`_text`）、`text_hi`（`_etext`） | `System.map` + 锚点 delta |
| 算法 / 权限 | `kprobe_hash_mul`、`kprobe_hash_shift`、`capfull` | 选项默认值 |
| BTF 结构偏移 | `task.*`、`cred.*`、`trace_event_file.*`、`event_trigger_data.*`、`hist_trigger_data.event_file`、`trace_event_call.*`、`trace_event_class.*`、`tracepoint.*`、`tracepoint_func.*`、`ftrace_event_field.*`、`kprobe.*`、`module_sect_attr.address`、`blocking_notifier_head.head`、`pipe_buffer.*` | `btf.bin` |

退出码：`0` 成功；`2` 参数 / 文件问题；`3` 缺必需符号或 BTF 类型；`4` 漏洞前提检查失败。

生成后可做两项自检：

```sh
# a) 键数量（应为 84 个数值键 + release + 可选 token）
grep -vE '^\s*(#|$)' "profiles/$(uname -r).txt" | wc -l

# b) 用同一份 System.map + btf.bin 重新生成并比对（应无输出）
python3 tools/gen_profile.py --map System.map --btf btf.bin \
    --release "$(uname -r)" --out /tmp/profile-check.txt 2>/dev/null
diff -u "profiles/$(uname -r).txt" /tmp/profile-check.txt
```

把匹配的 `System.map` 放到 `maps/<release>.map`，`ksud_bind` 会由 `chain.sh` 按 release 自动选择：

```sh
mkdir -p profiles maps
cp System.map "maps/$(uname -r).map"
```

### 3.1 引擎如何读取 profile

- 解析顺序：显式 `CVE99235_PROFILE` → `profiles/<release>.txt`（`CVE99235_PROFILE_DIR`
  可指定目录，否则先可执行文件旁、再当前目录）→ 编译进二进制的 12.8 / 12.9 兜底（可用
  `CVE99235_REQUIRE_PROFILE=1` 禁止兜底）。任何不匹配、缺键或读取失败都在写内核前 `exit 78`。
- `CVE99235_PROFILE` 指向文件时：**全部 84 个数值键缺一不可**，`release` 必须等于运行中的
  **完整** `uname -r`（`CVE99235_RELEASE` 仅测试用）；错误不会回退。
- `#` 之后的内容（整行或行内注释，包括生成器写在数值后的 `# 说明`）会被忽略。
- `run.sh` 和 `check_uhid.sh` 不再强制 `$D/profile.txt`，而是让 `railgun` 自动选档；
  `run.sh` 另外选 `maps/<release>.map`，缺 map 会在启动前失败。

---

## 4. 需要人工复核的点

`gen_profile.py` 能自动填好符号、BTF 偏移和默认算法常量，但以下内容需要对着新 `vmlinux` 复核。

### 4.1 KASLR 栈回溯锚点的函数内偏移

profile 默认假设：

- `ret_iter` = `__traceiter_rss_stat` 里 `blr` 的**返回地址**。当前 build：`+0x50` 是 `blr x8`
  （`0xffffffc0802498c8`），所以取 `+0x54`。
- `ret_mm` = `mm_trace_rss_stat` 里 `bl __traceiter_rss_stat` 的**返回地址**。当前 build：
  `+0x60` 是 `bl`（`0xffffffc0800ad8e4`），所以取 `+0x64`。
- `raw_event_start` = `trace_event_raw_event_rss_stat` 起始地址（脚本直接取符号）。

复核命令（12.9）：

```sh
# 查看 __traceiter_rss_stat 的 blr
python3 - <<'EOF'
from capstone import *
base=0xffffffc080000000; off=0x1c0
f=open('vmlinux','rb').read(); md=Cs(CS_ARCH_ARM64, CS_MODE_LITTLE_ENDIAN)
for ins in md.disasm(f[off+0x249878-base:off+0x249878-base+0x70], 0xffffffc080249878):
    print(hex(ins.address), ins.mnemonic, ins.op_str)
EOF
```

如果 `blr` / `bl` 的位置变了，用 `--ret-iter-delta` / `--ret-mm-delta` 重新生成即可，不用改代码。
`text_lo` / `text_link` 取 `_text`，`text_hi` 取 `_etext`（运行时调用点都在 `_etext` 以下）。

泄漏逻辑会用 `calls[i] - ret_iter` / `calls[i] - ret_mm` 找 2 MiB 对齐的 slide，并校验
`calls[0]` 落在 `[raw_event_start, raw_event_start + 0x2000)`、至少 6 帧落在 `[text_lo, text_hi)`。
锚点错时通常是 `auto slide failed`，**必须先用 `leak` 模式确认**再跑完整链。

### 4.2 kprobe 哈希与字段

profile 默认 `kprobe_hash_mul=0x61c8864680b583eb`、`kprobe_hash_shift=58`（64 桶），来自
`register_kprobe` 反汇编中的 `mul` + `lsr #0x3a`。若新 build 里 `kprobe_table` 的桶数或哈希
常量变了，用选项覆盖。`kprobe.*`、`module_sect_attr.*`、`tracepoint.funcs`、
`blocking_notifier_head.head` 等偏移由 `btf.bin` 自动取出。

### 4.3 vivo 防护门（逐项说明来源）

| 门 | 机制来源 | 地址来源 | 离线可推导？ |
|---|---|---|---|
| `vr`：`__tracepoint_sys_exit.funcs` → 写 0 | `mlc727/CVE-2026-99490` §3.4（不关它，读 trace 会卡死/杀 uid-0 进程） | `__tracepoint_sys_exit`（`System.map`）+ `tracepoint.funcs` 偏移（`btf.bin`） | **可以**，脚本自动生成 `sys_exit_funcs` |
| NHLE：`module_notify_list.head` → 写 0 | `mlc727/CVE-2026-99490` §3.4（不关它 `finit_module` 被拦） | `module_notify_list`（`System.map`）+ `blocking_notifier_head.head` 偏移（`btf.bin`） | **可以**，脚本自动生成 `module_notify_head` |
| PHLE：`hooks_defend .data + 0x308` → 写 0 | `mlc727/CVE-2026-99490` 的 PD2505 harness（`phle = data + 0x308`），12.8 真机日志 `phle cleared` 验证 | 模块内部偏移，`hooks_defend` 不在 boot 分区 | **不可以**；沿用 `phle_data_off=0x308` |
| `load_module` kprobe：清 `pre_handler`/`post_handler` | 12.8 真机阶段发现：logcat `hks-dfd: phlm num--=…` 拒绝 `init_module`，`gatewalk` 在 `kprobe_table` 找到 `load_module` / `load_module+8` 的 kprobe，清后 `init_module(垃圾 ELF)` 返回 `ENOEXEC=8` | `load_module`、`kprobe_table`（`System.map`）；`kprobe.*` 偏移（`btf.bin`）；哈希 `addr * 0x61c8864680b583eb >> 58`（`register_kprobe` 反汇编） | **可以**（符号/偏移/哈希均可离线取得；“存在这道门”是 12.8 真机的观察结论） |

`mlc727/CVE-2026-99490` 的适配流程也明确写着：“内核 ELF → 推两道门的链接期地址
（`VR_LINK`、`NHLE_LINK`）；`PHLE_DATA_OFF` 在 harness 源码里改那行并重编”。
也就是说：VR / NHLE 的**链接期地址**是离线从内核镜像推导的（本仓库由 `gen_profile.py` 完成），
只有 `PHLE_DATA_OFF` 和“`load_module` 上有 kprobe 门”这类厂商模块内部信息不是 boot 包能推导的。

如果新固件更新了 `vr` / `hooks_defend` 模块，需要拿到匹配的 `.ko` / 源码 / 同 build 的 99490
适配资料复核 `phle_data_off` 和门逻辑，**不要靠猜**。

---

## 5. 替换文件与真机测试

### 5.1 替换

需要替换（手机 `D=/data/local/tmp/ek99235`）：

| 文件 | 改动 |
|---|---|
| `maps/<release>.map` | **必须**放入新 build 的 `System.map`（`ksud_bind` 用它 + slide 合成 `/proc/sys/kernel/kallsyms`） |
| `profiles/<release>.txt` | **必须**放入新生成的 84 键 profile；引擎按完整 release 自动读取 |
| `railgun` / `ksud_bind` | 不用动（除非第 7 节：改代码重编译） |
| `ksud_from_manager.sh` / 管理器 | `ksud` 每次从已安装管理器获取；KMI 变化时需换对应 KMI 的管理器 |
| `run.sh` / `check_uhid.sh` / `chain.sh` | 不用动；KMI 变了改 `KMI=`，管理器包名变了改 `MGR=` |
| `CVE99235_PROFILE` / `CVE99235_SYSTEMMAP` | 可选：显式指定 profile / map，覆盖按 release 自动选择的结果 |

更新 `SHA256SUMS.txt`（覆盖 `railgun`、`ksud_bind`、`ksud_from_manager.sh`、`chain.sh`、`run.sh`、`check_uhid.sh`、
`profiles/*.txt`、`maps/*.map`）。建议先在独立目录（如 `/data/local/tmp/ek99235-new/`）验证，
确认成功后再替换；不要覆盖仍处于 `PARKING` 的旧引擎所依赖的文件。

### 5.2 测试顺序

1. **重启到干净状态**（换新内核本来就会重启；旧 boot 跑过链也应重启）。
2. 以 shell（uid 2000）运行只读预检：

   ```sh
   D=/data/local/tmp/ek99235-new sh /data/local/tmp/ek99235-new/check_uhid.sh
   ```

   重点看：`uname=` 与日志里的 `profile release=... running=...` 一致；`source=...` 显示用了
   哪个文件或 `builtin` 兜底；`profile=` / `system.map=` 显示脚本实际选中的路径；
   `uid=2000`；`/dev/uhid` 存在；`per_cpu_raw` 可读；最后 `SLIDE=0x...` 有值且 2 MiB 对齐。
   如果没有 `SLIDE` 或出现 `profile … error`，先修 profile / 锚点，不要进入完整链。

3. 可选：只读查看 `load_module` 的 kprobe（不写内核内存）：

   ```sh
   env CVE99235_MODE=gatewalk /data/local/tmp/ek99235-new/railgun auto 400
   ```

4. 正式运行：

   ```sh
   D=/data/local/tmp/ek99235-new sh /data/local/tmp/ek99235-new/run.sh
   ```

   日志中应依次出现：`profile release=... running=... source=...`、`auto slide=0x...`（或
   `stacktrace slide=0x...`）、`vr disarmed: *0x...=0`、`selinux_state=0x... -> permissive`、
   `hooks_defend .data=0x... phle=0x...` / `phle cleared`、`nhle cleared: *0x...=0`、
   `kprobe gate: cleared N load_module handler(s)`、`gate probe init_module(junk): rc=-1 errno=8`、
   `kallsyms: N symbols`、`namespace ready`、`RESULT=OK module_loaded=1`；
   `reclaim: ksu su verified`、`RECLAIM=ok ...`（若 `uid-drop check failed` 则会停在
   `PARKING`，12.8 真机即如此）；`kernelsu` 出现在 `/proc/modules`；
   `/system/bin/su -c id` 为 `uid=0 ... u:r:ksu:s0`，`getenforce` 为 `Enforcing`
   （由 KSU late-load 完成后恢复）。

5. 失败时看 `run.log`、`chain.log`、`DONE` 和 README 的「失败与恢复」表：
   - `auto slide failed`：profile / KASLR 锚点没对齐；
   - `profile …` / 退出码 78：profile 缺键、格式错或 release 不匹配；
   - `no UHID fd`：不是 shell 身份或 `/dev/uhid` 权限变化；
   - `slot not verified` / `round … verify`：喷射没收回 slot，该 boot 已污染，重启再试；
   - `Cannot parse kallsyms`：`System.map` / slide / `ksud_bind` 或 `ksud` KMI 不匹配；
   - `init_module ... EPERM`：`load_module` kprobe 门或模块签名 / 厂商保护未按预期清除。

**只有在日志显示 `PARKING` 时才需要保留进程；不要 `kill` 处于 `PARKING` 的 `railgun`；要清掉临时 root 就重启。**
不要用管理器里的「安装 / boot-patch / 刷写」按钮替代本流程；本方案只走 `ksud late-load`，不改 boot。

---

## 6. 最后的停止条件

出现以下任一情况，应停止并重新评估，而不是继续调地址：

- `field_var_hist` 已改成 `{file, cmd}` 或等价修复 → UAF 前提不存在；
- `hist_trigger_data` 不再落普通 kmalloc-2k，或 `CONFIG_RANDOM_KMALLOC_CACHES=y` 导致 UHID 无法复用；
- 缺 `UHID` / `TRACING` / `HIST_TRIGGERS` / `KPROBES` / `KPROBE_EVENTS`，或 UHID / tracefs 被 SELinux 拒绝；
- `CONFIG_MODULE_SIG_FORCE=y` 或厂商强制模块签名，清 kprobe 也无法 `init_module`；
- 新固件改了 `vr` / `hooks_defend` 的门逻辑，且没有匹配模块文件、源码或同 build 的 99490 适配资料
  可确认 `PHLE_DATA_OFF` 和 notifier / kprobe 目标（不要靠猜）；
- KMI 或主版本变化，没有对应 KMI 的 `ksud` / 内嵌 LKM；
- 拿不到匹配 build 的 `System.map` / BTF，或无法确认 `_text` 链接基址。

错误的偏移或门地址有可能导致 kernel panic / 重启。测试前保留当前可用的旧包；出错后先重启到干净状态。

---

## 7. 需要改代码 / 重编译的情形

以下情况 profile 解决不了，需要改 `source/` 并重编译 `railgun`（见 README「从源码构建」）：

1. 想把某个新 build 设为**内置兜底**：把生成的 profile 放到 `profiles/<release>.txt`，并在
   `source/profile.rs` 的 `BUILTIN_PROFILES` 里加入 `include_str!`；同步更新
   `RELEASE_TARGET` / `RELEASE_LEGACY` 相关测试后 `cargo test` 并重编译。
2. payload 内部布局变化（`CRED_OFF`、假对象偏移、`0x520/0x540/0x560/0x570` 字符串位置等）——
   例如 BTF 偏移变化导致假对象互相重叠，需要重新排布 `build_payload()` / `verify_slot()`。
3. 漏洞链逻辑变化（`trace_events_hist.c` 的释放路径、CFI、`static_call` 实现、
   `module_sect_read` 签名等）。
4. 新增 profile 字段或新的算法常量（先改 `profile.rs` 的 `define_profile!` 和 README / 本指南的字段表）。

> 仓库里的 `railgun` 二进制与 `source/` 必须来自同一次构建；不要只改源码而不更新二进制。
> 重新编译前先跑 `cargo test`（10 个测试）；如果改了 profile 字段，还要同步
> `tools/gen_profile.py`、`docs/PROFILE.md` 与 `profiles/*.txt` 的键集合（84 个）。

## 8. 修改后的回归检查清单

改动代码、脚本或文档后，在电脑上可以做的最小检查：

```sh
sh -n run.sh && sh -n check_uhid.sh && sh -n chain.sh       # 脚本语法
python3 -m py_compile tools/gen_profile.py                  # 生成器语法
cd source && cargo test                                     # 10 个单元测试
python3 ../tools/gen_profile.py \
    --map "../maps/6.12.81-android16-6-gc3e244f20fca-abogki576505657-4k.map" \
    --btf /path/to/12.8/btf.bin \
    --release 6.12.81-android16-6-gc3e244f20fca-abogki576505657-4k \
    --out /tmp/p.txt && diff -q /tmp/p.txt \
    "../profiles/6.12.81-android16-6-gc3e244f20fca-abogki576505657-4k.txt"   # profile 可复现
(cd .. && sha256sum -c SHA256SUMS.txt)                      # 校验和
```
