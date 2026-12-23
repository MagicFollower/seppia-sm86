# seppia-start-qwen4_V1.cmd 说明

V1 首版落地：用 **Seppia `snenging/seppia-sm86` 预编译引擎**在本机跑 Qwen4-35B-A3B，**只写启动器，不改引擎和模型权重**。默认参数对齐本机（RTX 3080 Ti 12 GB + 96 GB 内存）真实 `bench` 实测最快的那组：**`kv=seal2` + `ctx=16384` + 原生 MTP `k=7` + `--vram-budget auto` + PLE 走锁页内存**（实测 decode **chat 147.7 / code 182.5 tok/s**，不下载额外草稿权重、不单独下载 PLE 文件）。菜单结构与 `strata-start-qwen4_V2.12.cmd` 一致：**参数档位 → 快速启动确认（回车跳过所有菜单）→ 逐级参数菜单**，并支持 **自动识别模型 + 手动输入模型全路径**。

- 脚本：[seppia-start-qwen4_V1.cmd](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd)（GBK / 代码页 936、CRLF、无 BOM）
- 前期调研报告：[seppia引擎运行Qwen4 35bA3b调研报告.md](file:///E:/Qwen4-35B-A3B-1/seppia%E5%BC%95%E6%93%8E%E8%BF%90%E8%A1%8CQwen4%2035bA3b%E8%B0%83%E7%A0%94%E6%8A%A5%E5%91%8A.md)
- 目标硬件：RTX 3080 Ti 12 GB 显存 + 96 GB 系统内存
- 本机引擎：`E:\seppia\seppia-sm86-v0.8.2-r1\bin\seppia.exe`（v0.8.2，CUDA 13.3，sm_86，已就位且 SHA256 校验通过）
- 本机已实测模型：`D:\Edge-Download\Swift-Qwen4-35B-A3B-Uncensored-Heretic-UD-Q4_K_XL-00001-of-00002.gguf`（+ 第 2 分片）

## 期望流程：下载引擎 → 跑脚本 → 选模型 → 自动启动

引擎已经下载解压到 `E:\seppia\seppia-sm86-v0.8.2-r1\` 时，直接双击脚本即可。新机器上手动准备引擎（本脚本**不自动下载 exe 或模型**）：

1. 下载 sm86 分支预编译包 `seppia-sm86-v0.8.2-r1-win64-sm86.zip`（约 496 MB）：
   `https://github.com/snenging/seppia-sm86/releases/download/sm86-v0.8.2-r1/seppia-sm86-v0.8.2-r1-win64-sm86.zip`
   GitHub 直连慢时可用下载器或镜像加速前缀（如 `https://ghfast.top/` + 原链接）下载。
2. 校验 zip（可选但推荐）：
   `certutil -hashfile "压缩包路径.zip" SHA256`
   正确 SHA256 = `873c5a1be8acc865e13a0837648e79b970c7774339de42cf391ff899a926a42a`
   官方哈希清单：`https://github.com/snenging/seppia-sm86/releases/download/sm86-v0.8.2-r1/SHA256SUMS.txt`
3. 解压到 `E:\seppia`（支持解压后多一层 `seppia-sm86-v0.8.2-r1` 目录，脚本两种布局都会找）。放在其它位置就设 `SEPP_EXE` 指向 `seppia.exe`。
4. **不要直接运行 fork 仓库里的 `install.ps1`**：它指向的是上游 `sfumato-ai/seppia`，不是 sm86 分支的发布包。

双击后的交互顺序（和 Strata 启动器同款节奏）：

1. **模型选择**：列出自动扫描到的候选主模型（编号 + 文件大小），可回车选 1、输入编号、或直接粘贴/拖入 `.gguf` 全路径、模型文件夹路径，输 `q` 取消。
2. **参数档位**：`1 turbo`（默认）/ `2 balance` / `3 long`，输入无效会提示并重问。
3. **草稿加速方案**：`1`–`6` 选投机解码草稿方案（默认回车选 1 = 原生 MTP `k=7`；本机已自动检测到 DFlash2 权重，`2/3/4` 可直接选用）。可用 `/Drafter` 参数或 `SEPP_DRAFTER` 环境变量跳过此菜单。
4. **快速启动确认**：列出当前档位与所选草稿方案的参数摘要，`Y` 或直接回车立即启动（跳过后面 8 个菜单），输 `n` 进入逐级微调。
4. 脚本在 `<脚本目录>\seppia-run\` 生成可独立双击复用的 `seppia-qwen4-launch.bat` 与 `launch-params.txt`，然后**另开一个独立服务窗口**运行 `seppia serve`，原启动器轮询 `/v1/models` 等引擎就绪后自动打开浏览器聊天页。

## 自动识别模型 + 手动输入模型全路径

对应代码：[:PARSE](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd#L60)、[:RESOLVE_MODEL](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd#L363)、[:NORMALIZE_MODEL_IN](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd#L399)、[:MENU_MODEL](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd#L415)、[:CHECK_SHARDS](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd#L506)。

### 1. 自动识别（默认）

自动扫描以下目录（不递归全盘，几秒内完成）：

- 脚本所在目录及其 `models\`、`model\` 子目录（或脚本放在模型目录里直接运行）
- 常见下载与模型目录：`D:\Edge-Download`、`E:\Edge-Download`、`E:\Qwen4-35B-A3B`（含 `models`）、`D:\models`、`E:\models`、`%USERPROFILE%\Downloads`
- 额外目录可用环境变量 `SEPP_MODEL_DIR` 追加（多个用分号隔开）

筛选与排序规则：

- 文件名含 `qwen4`，排除 `mmproj`（视觉投影）、`dflash`/`draft`（草稿）、`ngram`/`ple`（PLE 表）以及小于 1 GB 的小文件。
- 多分片模型只取 `-00001-of-` 第 1 分片；脚本会自动核对全部 `-0000N-of-` 分片是否齐全，并检查目录里有没有浏览器未下载完的 `.crdownload` 文件。
- 量化优先级：`IQ4_XS` > `IQ4_NL` > `IQ3_XXS` > `Q4_K_M` > `Q4_K_XL` > `Q5_K_M`，同量化按路径排序，最多列出 12 个候选。

### 2. 手动输入模型全路径（5 种方式，任选其一）

| 方式 | 示例 |
|---|---|
| 交互提示符直接粘贴 / 拖入 | 在“请输入选择或模型路径：”后粘贴或拖入文件/文件夹，回车（支持带引号、空格、`&` 的路径；读取时关闭延迟扩展，路径里的 `!` 也不会丢） |
| 位置参数 | `seppia-start-qwen4_V1.cmd "D:\models\xxx-00001-of-00002.gguf"` |
| `/Model` 命名参数 | `seppia-start-qwen4_V1.cmd /Model "D:\models\xxx-00001-of-00002.gguf"` |
| 文件夹路径 | `seppia-start-qwen4_V1.cmd "D:\models\ud"` 或在提示符粘贴文件夹路径（自动在该目录及其一层子目录里挑最合适的主模型） |
| 环境变量 | 先 `set SEPP_MODEL=D:\models\xxx-00001-of-00002.gguf` 再运行脚本（适合路径含特殊字符的批处理调用） |

**输入容错与保护**：

- 传了第 2 或后续分片（如 `-00002-of-00002.gguf`）时，自动在同目录找并改选 `-00001-of-00001` 对应的第 1 分片；找不到第 1 分片会报明确错误。
- 自动剥掉拖入路径自带的成对引号；支持含 `&`、空格的路径。
- 显式指定的路径不存在、不是 `.gguf`、或文件夹里找不到主模型：直接以退出码 `20` 失败并打印中文原因（交互输入则提示重输，连续 5 次无效退出）。
- 本 fork 的 Qwen4 主模型走 GGUF（`qwen4exp` 架构），不支持 safetensors / EXL3 主权重。

> **命令行参数写法注意**：Windows 批处理会把 `=` 当成参数分隔符（`/Port=8125` 会被拆成 `/Port` 和 `8125` 两个参数导致解析错位），所以命名参数统一用**空格分隔**：`/Model "路径"`、`/Port 8125`。

## 参数档位（模板）供选择

对应代码：[:MENU_PROFILE](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd#L600)、[:APPLY_PROFILE_DEFAULTS](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd#L623)。

| 档位 | 菜单输入 | KV 量化 | 上下文 | prefill-chunk | 草稿器 | 适用场景 |
|---|---|---|---|---|---|---|
| **turbo（默认）** | `1` 或 `turbo` | `seal2`（2.41 bit/val） | 16384 | 1024 | 默认原生 MTP `k=7`（下一步可选草稿方案） | 日常聊天/写代码，12G 显存下速度最快 |
| **balance（均衡）** | `2` 或 `balance` | `seal4`（近无损 KV） | 32768 | 1024 | 默认原生 MTP `k=7`（可改） | 对 KV 精度更敏感、上下文 32K 以内 |
| **long（长上下文）** | `3` 或 `long` | `seal2` | 131072 | 1024 | 默认原生 MTP `k=7`（可改） | 长文档/长代码库，`seppia plan` 已验证 FEASIBLE |

选完档位后先进入草稿方案选择（见下一节），再进入快速启动确认页（对齐 Strata 的 `MENU_QUICKSTART`）：

```text
当前将使用 turbo 档参数与所选草稿方案（回车直接按此启动；输入 n 进入逐项微调）：
  KV=seal2  ctx=16384  prefill-chunk=1024  草稿器=mtp（k=7，use-df2=0）
  ...
按此快速启动？ [Y/n]（默认 Y）：
```

- 回车或 `Y`：跳过所有细节菜单直接生成启动文件并启动。
- `n`：依次进入 8 个细节菜单——草稿方案（与启动时同一套 1–6 方案菜单）、上下文长度、KV 量化、显存预算与余量、主机内存与 PLE（`moe-host-budget` / `kv-host-budget` / `ple-io` / `lm-head-q6`）、默认思考强度 `effort`、NVMe L3 前缀缓存、服务端口。每个菜单空回车都保留当前值。
- 想完全不弹菜单直接跑：命令行加 `/Quick`，或设 `SEPP_QUICK=1`。

## 草稿加速方案选择（启动菜单第 3 步）

对应代码：[:MENU_SCHEME](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd#L652)、[:APPLY_SCHEME_CHOICE](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd#L695)。

| 方案编号 | 方案名称 | 生成的引擎参数（示意） | `seppia plan` 对应草稿器描述 | 说明 |
|---|---|---|---|---|
| **1（默认，回车）** | **原生 MTP k7** | `--drafter mtp --draft-tokens 7` | `MTP-3 (q4)` | 用主模型 GGUF 内置 `blk.40` MTP 头，无需外部权重；本机实测 chat 147.7 / code 182.5 tok/s（bench 口径） |
| **2** | **DFlash2 线性草稿** | `--drafter dflash2 --drafter-path <DF2目录> --draft-tokens 6 --quant kv=...,draft=int4` | `DFlash2 (int4 \| T<=7)` | 独立 5 层小草稿模型一次性并行提出 6 个草稿位置 + 1 保底位（窗口 T<=7）。注意不传 `k` 时 DFlash2 默认窗口只有 `T<=3`，所以方案 2 显式给 `k=6` |
| **3** | **Tree-DFlash2 树状草稿** | `--drafter dflash2 --drafter-path <DF2目录> --draft-tokens 7` | `Tree-DFlash2 (int4 \| T<=8)` | 窗口拉满到 DFlash2 原生块大小 `block_size=8`，并用树状分支候选验证：主路径猜错时分支仍可能接住，每轮验证开销略增 |
| **4** | **DFlash2 + Suffix 混合** | `--drafter hybrid --drafter-path <DF2目录> --draft-tokens 6` | `DFlash2 (int4 \| T<=7) + Suffix` | 双草稿器：DFlash2 负责猜新内容，`Suffix`（n-gram 匹配器，不跑神经网络）直接在上下文/已生成代码里找重复片段猜后续 token。对应 Strata 的“DFlash2 + suffix”思路。把 k 设为 `7` 即变为 `Tree-DFlash2 + Suffix`（可用 `SEPP_DRAFT_TOKENS=7`） |
| **5** | **MTP + Suffix 自适应混合** | `--drafter hybrid`（不传 `--drafter-path`、不传 `--draft-tokens`） | `Adaptive MTP-1 (q4) + Suffix` | 不传 DFlash2 路径时，`hybrid` 自动走“自适应 MTP-1 + Suffix”；`k` 留空让引擎自己按接受率动态调整窗口 |
| **6** | **不用草稿** | `--drafter none` | 无（纯自回归） | 基线对照用 |

**DFlash2 权重与自动检测**：

- 已在本机下载官方 DFlash2 权重到 **`E:\seppia\dflash2-qwen4\`**（`model.safetensors` 790,326,352 字节 + `config.json`，来源 HuggingFace `RadixArk/Qwen4-35B-A3B-Dflash2`，经 `hf-mirror.com` 下载；`block_size=8`，`config.json` 声明 `dflash_config.target_layer_ids=[19,23,27,31,35]`）。它与 Strata 用的是同一个官方 DFlash2 草稿模型（Strata 会把 safetensors 转成自家 `.pack`，Seppia 直接读 `.safetensors` 目录）。
- 脚本自动检测顺序：`SEPP_DRAFTER_PATH` → `E:\seppia\dflash2-qwen4` → 脚本同级 `dflash2\` → `E:\seppia\dflash2` → `E:\Qwen4-35B-A3B\dflash2` 等（只含 config/README 没有 `.safetensors` 的目录会被正确排除，例如 `E:\Qwen4-35B-A3B\dflash2`）。
- 选方案 `2/3/4` 时若已检测到权重，直接用不弹路径提示；若未检测到，会提示粘贴 DFlash2 目录（含 `.safetensors`）或草稿 `.gguf` 路径，空回车或无效路径则自动回退为方案 1（原生 MTP `k=7`）并打印中文警告，避免引擎起来即退出。

**非交互指定方式**：

```bat
rem 命令行直选方案（编号 1-6 或名称别名 mtp / dflash2 / df2 / tree / treedf2 / hybrid-df2 / hybrid / mtphybrid / none），跳过方案菜单
seppia-start-qwen4_V1.cmd /Drafter 3

rem 组合环境变量精细控制（设置 SEPP_DRAFTER 后也会跳过方案菜单）
set SEPP_DRAFTER=hybrid & set SEPP_USE_DF2=1 & set SEPP_DRAFT_TOKENS=7
seppia-start-qwen4_V1.cmd /Quick
```

## V1 默认参数集（turbo 档 = 实测最快那组）

| 参数 | 默认值 | 作用与实测依据 | 代码位置 |
|---|---|---|---|
| `--vram-budget` / `--vram-reserve` | `auto` / `512mb` | 自动用空闲显存分配专家槽；实测峰值约 11.6 / 12.0 GiB，余量 512 MiB 够桌面用 | [:APPLY_PROFILE_DEFAULTS](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd#L623) |
| `--quant` | `kv=seal2`（选 DFlash2 时 `kv=seal2,draft=int4`） | SealKV 2.41 bit/val，12G 卡省显存首选 | 同上 |
| `--lm-head-q6` | `on` | 把 lm_head 压到 Q6_K，腾出约 0.26 GiB 显存给专家槽 | 同上 |
| `--ctx` / `--kv-grow` | `16384` / `on` | 16K 是实测甜点（比 4K/8K 还快，见下表）；弹性 KV 按增长映射，避免预留吃满专家缓存 | 同上 + `:WRITE_LAUNCH` |
| `--prefill-chunk` | `1024` | 12G 显存下 prefill 与专家槽占用的平衡点 | 同上 |
| `--moe-host-budget` / `--spill-mode` | `auto` / `auto` | 溢出冷专家放锁页内存，缺失专家经 PCIe 流式到 GPU 算（`spill_mode=gpu`） | 同上 |
| `--kv-host-budget` | `2gb` | L2 锁页 KV 前缀停放上限。默认会要到十几 GB，把 `--kv-host-budget` 压到 2G 后给专家权重让出锁页额度 | 同上 |
| `--ple-io` / PLE 路径 | `auto`（实测自动选 `ram`） | PLE n-gram 表（约 10.73 GiB）放主机内存 UVA 零拷贝读取；本模型 PLE 权重在第 2 分片内，加载器自动读取，**不传 `--ple-path`** | [:DETECT_PLE](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd#L541) |
| `--drafter` / `--draft-tokens` | `mtp` / `7`（默认不受本地是否有 DFlash2 影响；由草稿方案菜单或 `SEPP_DRAFTER` 决定） | 模型 GGUF 自带 `blk.40.nextn.*` MTP 权重，无需额外下载；方案 2–5 见上一节 | [:DETECT_DRAFTER](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd#L570) |
| `--embed-host` / `--no-vision` | `on` / 固定开启 | 词嵌入放主机内存省显存；12G 卡关闭视觉编码器 | `:WRITE_LAUNCH` |
| `--default-effort` | `low` | 默认思考强度（请求自带参数优先） | `:WRITE_LAUNCH` |
| `--kv-disk` | `off`（默认） | NVMe L3 前缀缓存默认关；需要多轮长前缀复用可在菜单或 `SEPP_KV_DISK` 开 | 同上 |
| `--port` / `--lang` | `8100` / `zh-CN` | 服务端口（避免和 Strata 的 8080 冲突）与中文界面语言 | 同上 |
| 环境变量 `SEPPIA_PRUNED_UNEMBED=0` / `SEPPIA_HOST_PIN_LIMIT_MB=65536` | 写入生成的 bat | 关闭剪枝 unembed；把锁页内存上限放宽到 65536 MiB（64 GiB），避免专家+PLE+KV 合计锁页撞上 Windows 默认约 48 GB 上限 | `:WRITE_LAUNCH` |

## 本机真实实测数据（RTX 3080 Ti 12G + 96G，Swift UD-Q4_K_XL）

测试条件：`seppia.exe bench <模型> --suite smoke --limit 1 --runs ... --tokens 256`，`kv=seal2`、`vram-budget auto`、`vram-reserve 512mb`、`prefill-chunk 1024`、`lm-head-q6 on`、`embed-host on`、`no-vision`，环境变量 `SEPPIA_PRUNED_UNEMBED=0`、`SEPPIA_HOST_PIN_LIMIT_MB=65536`。测试日期 2026-12-23。

| 配置 | 上下文 | chat decode | code decode | 每轮验证接受 token | 专家缓存命中率 |
|---|---|---|---|---|---|
| 无草稿基线（`--drafter none`） | 32768 | **106.4 tok/s** | **102.2 tok/s** | — | 87.6% |
| 原生 MTP `k=7` | 4096 | 129.8 tok/s | 162.8 tok/s | 2.68 / 4.60 | 83.7% |
| 原生 MTP `k=7` | 8192 | 143.1 tok/s | 176.3 tok/s | 2.68 / 4.60 | 83.3% |
| **原生 MTP `k=7`（默认 turbo 档）** | **16384** | **147.7 tok/s** | **182.5 tok/s** | 2.68 / 4.60 | 84.2% |
| 原生 MTP `k=4` | 8192 | 122.9 tok/s | 149.9 tok/s | 2.37 / 3.60 | 83.8% |

补充实测事实：

- **加载很快**：模型加载 + CUDA graph 捕获仅约 **24.9 秒**（热页缓存下）。
- **显存与专家驻留**：`vram-budget auto` 下约 6.5–7.1 GiB 分给专家 LRU 槽（约 82/256 每层槽 × 40 层），20.3 GiB 专家权重锁页在主机内存，40 层专家按 LRU 自动换入换出，命中率约 84–88%。
- **PLE 表**：日志确认 `PLE io=ram (UVA pinned 10.73 GiB, zero-copy GPU gather)`，直接读模型第 2 分片，零额外下载。
- **波动**：投机解码受输出内容和页缓存/频率影响有 ±8% 左右波动；`k=7` 明显优于 `k=4`（代码接受长度 4.60 vs 3.60）。

## 命令行用法与 `SEPP_*` 环境变量

完整帮助运行 `seppia-start-qwen4_V1.cmd /?`（见 [:HELP](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd#L253)）。

### 常用命令行

```bat
rem 双击：自动找模型 + 档位菜单 + 草稿方案选择 + 快速启动确认
seppia-start-qwen4_V1.cmd

rem 免菜单极速启动（自动选第 1 候选模型 + turbo 档 + 默认 MTP k7）
seppia-start-qwen4_V1.cmd /Quick

rem 直选草稿方案（1=原生MTP k7，2=DFlash2 T<=7，3=Tree-DFlash2 T<=8，4=DFlash2+Suffix，5=MTP+Suffix自适应，6=无草稿）
seppia-start-qwen4_V1.cmd /Drafter 4

rem 指定模型全路径（位置参数或 /Model）+ 指定端口（空格分隔！）
seppia-start-qwen4_V1.cmd "D:\Edge-Download\Swift-Qwen4-35B-A3B-Uncensored-Heretic-UD-Q4_K_XL-00001-of-00002.gguf" /Port 8125

rem 只生成启动文件和参数清单，不启动引擎（用来核对参数）
seppia-start-qwen4_V1.cmd /DryRun /Quick
```

### 环境变量覆盖（优先级高于菜单与默认值）

菜单跑完、`VALIDATE` 之前统一由 [:APPLY_ENV_OVERRIDES](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd#L884) 应用，非法值会被 [:VALIDATE](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd#L924) 拦下并返回退出码 `20`：

| 变量 | 可选值 / 默认 | 说明 |
|---|---|---|
| `SEPP_EXE` | `seppia.exe` 全路径 | 手动指定引擎位置 |
| `SEPP_MODEL` / `SEPP_MODEL_DIR` | 模型全路径 / 额外扫描目录 | 指定模型或扩展自动扫描目录 |
| `SEPP_QUICK` | `1` | 等同 `/Quick` |
| `SEPP_PROFILE` | `turbo` / `balance` / `long`（默认 `turbo`） | 直接定档位、跳过档位菜单 |
| `SEPP_PLE` | PLE `.gguf` 路径 | 模型不带内置 PLE 时手动指定外部表（存在才生效，否则告警并走自动查找） |
| `SEPP_DRAFTER` | `mtp` / `dflash2` / `hybrid` / `suffix` / `auto` / `none`（默认 `mtp`，设置后跳过方案菜单） | 传给引擎 `--drafter` 的类型 |
| `SEPP_USE_DF2` | `1` / `0`（默认 `0`） | 配合 `SEPP_DRAFTER=hybrid`：`1` = DFlash2+Suffix 混合，`0` = MTP+Suffix 自适应混合（`SEPP_DRAFTER=dflash2` 自动按 1 处理） |
| `SEPP_DRAFTER_PATH` | 含 `.safetensors` 的目录或 `.gguf` | DFlash2 草稿权重位置（缺省自动查找 `E:\seppia\dflash2-qwen4` 等目录） |
| `SEPP_DRAFT_TOKENS` | `1`–`7` 或 `auto`（默认 `7`） | 草稿 token 数 k；`auto` = 清空该参数不传 `--draft-tokens`，让引擎按草稿器默认窗口运行（方案 5 默认走这个逻辑） |
| `SEPP_KV` | `seal2` / `seal4` / `seal42` / `seal3` / `int8` / `fp8` / `bf16` | KV 量化 |
| `SEPP_CTX` | `1024`–`1048576`（默认 `16384`） | 上下文长度 |
| `SEPP_PREFILL` | `512` / `1024` / `2048` / `4096` / `8192` | prefill chunk |
| `SEPP_VRAM_BUDGET` / `SEPP_VRAM_RESERVE` | `auto` 或 `10gb` 等 / `512mb` | 显存预算与安全余量（也接受 `off`） |
| `SEPP_MOE_HOST` | `auto` / `off` / `24gb` 等 | 主机专家锁页预算 |
| `SEPP_SPILL_MODE` | `auto` / `hybrid` / `gpu` | 溢出专家计算方式 |
| `SEPP_KV_HOST_BUDGET` | `2gb` 等 / `off` | KV 前缀锁页停放预算 |
| `SEPP_PLE_IO` | `auto` / `ram` / `mmap` / `direct` | PLE 表读取方式 |
| `SEPP_LMHEAD_Q6` | `on` / `off` | lm_head Q6_K 压缩 |
| `SEPP_EFFORT` | `none` / `minimal` / `low` / `medium` / `high` | 默认思考强度 |
| `SEPP_PORT` | `1`–`65535`（默认 `8100`） | 端口覆盖值（最后应用，若同时设了 `/Port`，以 `SEPP_PORT` 为准） |
| `SEPP_KV_DISK` / `SEPP_KV_DISK_BUDGET` | `off` / `auto` / 目录；预算默认 `32gb` | NVMe L3 前缀缓存 |
| `SEPP_HOST_PIN_MB` | 默认 `65536`（MiB） | 写入 bat 的 `SEPPIA_HOST_PIN_LIMIT_MB` |
| `SEPP_FOREGROUND` | `1` | 在当前窗口前台运行 seppia（默认另开服务窗口） |
| `SEPP_NO_BROWSER` | `1` | 就绪后不自动开浏览器 |
| `SEPP_READY_TIMEOUT` | 秒数，默认 `600` | 等待引擎就绪超时 |
| `SEPP_WORK` | 目录路径 | 覆盖启动文件输出目录（默认 `<脚本目录>\seppia-run`） |
| `SEPP_EXTRA_ARGS` | 原样参数串 | 追加给 `seppia serve` 的额外参数（自行注意引号） |

优先级规则：模型路径取 `SEPP_MODEL` 覆盖位置参数/`/Model`；端口方面 `/Port` 先覆盖档位默认值，随后 `SEPP_PORT` 在统一环境变量覆盖阶段最后生效（两者同时设时以 `SEPP_PORT` 为准）。交互菜单先于 `SEPP_*` 运行参数覆盖执行，因此 `SEPP_KV`、`SEPP_CTX` 这类变量始终能覆盖菜单里选的值。日常使用每种参数只设一种来源即可。

## 启动后怎么用

服务默认监听 `http://127.0.0.1:8100`：

- **内置聊天 UI**：`http://127.0.0.1:8100/`（启动器就绪后会自动打开，除非设了 `SEPP_NO_BROWSER=1`）
- **OpenAI 兼容接口**：`base_url = http://127.0.0.1:8100/v1`，模型 id 为 `qwen4-35b-a3b`（也可先 GET `/v1/models` 确认），支持 `/v1/chat/completions`
- **Anthropic 兼容接口**：`http://127.0.0.1:8100/v1/messages`

**停止服务**：到标题为 `Seppia Qwen4 服务窗口` 的窗口按 `Ctrl+C` 或直接关窗口。启动器主窗口就绪后自己退出，不会带走服务；下次想直接复用上次参数，双击 `seppia-run\seppia-qwen4-launch.bat` 即可。

**端口冲突处理**：启动前脚本用 PowerShell `Get-NetTCPConnection -LocalPort` 探测监听（失败回退 `netstat -ano` 精确匹配端口+`LISTENING`），发现端口被占会报错退出（退出码 `20`）而不会强杀对方进程。换端口加 `/Port 8200` 或设 `SEPP_PORT` 即可。

## 验证情况

1. **技能静态检查**：用 `windows-cmd-scripting` 技能的 `scripts/Test-CmdScript.ps1 -Fix -SourceEncoding Utf8 -Run` 检查并转码：结果 **PASS，0 error，0 warning**，GBK（936）、CRLF、无 BOM，`/?` 帮助可正常执行。
2. **逻辑回归（T0–T8 全过）**（`/DryRun` 或快速退出路径，不真启引擎）：
   - T0 `/DryRun /Quick`：自动选中 `D:\Edge-Download` 的 `Swift-...-UD-Q4_K_XL-00001-of-00002.gguf` 与 `E:\seppia\seppia-sm86-...` 引擎，RC=0。
   - T1 手动粘贴第 2 分片路径：自动纠正为第 1 分片并输出“已选手动路径模型”，RC=0。
   - T2 带引号且路径含 `&`（通过目录联接构造）的手动路径：解析成功，RC=0。
   - T3 错误路径后输 `q`：提示“文件或目录不存在”，最终取消 RC=10。
   - T4 手动输入文件夹路径：自动挑出目录内主模型，RC=0。
   - T5 位置参数给模型 + 完整走一遍菜单（选 balance、再逐级改 KV、端口 8123 等）：最终摘要 `kv=seal4 ctx=16384 端口=8123`，RC=0。
   - T6 `SEPP_KV=bogus_kv`：被参数校验拒绝，RC=20。
   - T7 伪造 3 分片模型只给第 1 分片：检出“应有 3 个分片，当前还缺 2 个”。
   - T8 显式给不存在的模型路径：直接失败，RC=20。
3. **真实端到端 `serve` 测试（通过）**：以 `seppia-start-qwen4_V1.cmd /Quick /Port 8125` 启动（`SEPP_NO_BROWSER=1`）：
   - 启动器返回码 **0**，从调起到 `/v1/models` 就绪耗时 **35.0 秒**；`/v1/models` 返回模型 id `qwen4-35b-a3b`。
   - 请求 `/v1/chat/completions`（提示词“只回复两个字：在跑”）：**1.04 秒**返回，回复内容精确为 **`在跑`**（usage：prompt 28 + completion 35 = 63 token）。
   - 测试结束后已正常停掉测试 `seppia.exe`（PID 9460）及其服务窗口（PID 10076），复查无残留 `seppia.exe` 进程；随后用 `/DryRun /Quick` 重新生成了 `seppia-run\` 下的启动文件，确认默认端口恢复为 `8100`、无测试端口残留。
   - 附注：自动化测试脚本不能用 `subprocess.run(capture_output=True)` 管道捕获启动器输出（`start` 出来的独立服务窗口会继承管道句柄，导致测试脚本一直等不到 EOF），测试时改为重定向到日志文件即正常；双击或直接命令行运行无此问题。
4. **新增草稿方案菜单测试（全过，`/DryRun` 不启引擎不占 GPU）**：
   - 交互菜单方案 1–6 逐个走一遍：生成的 `seppia-qwen4-launch.bat` 中 `--drafter`、`--drafter-path`、`--draft-tokens` 均与上表完全一致（含方案 5/6 正确省略 `--draft-tokens`）。
   - 输入非法编号（`9`）提示重输、别名 `hybrid-df2` 识别正常；快速启动选 `n` 后在细节菜单里切换方案正常。
   - `/Drafter 4` 直选正常，`/Drafter bogus` 返回 RC=20。
   - 环境变量 `SEPP_DRAFTER=hybrid SEPP_USE_DF2=1`、`SEPP_DRAFT_TOKENS=auto` 生成参数正确；`SEPP_DRAFTER=bogus`、`SEPP_DRAFT_TOKENS=9`、`SEPP_DRAFTER=hybrid + SEPP_USE_DF2=5` 均被 `VALIDATE` 拦截返回 RC=20。
   - 原有模型路径与参数回归 T0–T8 重跑仍全部通过；测试结束后已用 `/DryRun /Quick` 重置生成文件为默认 `mtp k7` + 端口 `8100`。

## 风险与回退

- **许可证 BUSL-1.1**：Seppia 采用 Business Source License 1.1，个人/研究/内部使用免费，商用有营收门槛（USD 100 万相关营收线），商用前请阅读引擎目录里的 LICENSE。
- **单槽单请求**：当前 Seppia 的 Qwen4 服务路径以单并发槽为主，不适合同时塞多个客户端高并发请求（多请求会排队）。
- **`spill_mode_gpu_fallback` 警告属预期**：UD-Q4_K_XL 这类 K-quant 专家组不支持“CPU 原地算 miss”，引擎会自动走 GPU 流式计算并在日志打一次 `spill_mode_gpu_fallback(x1: ...)`，**不是报错**，本机 147/182 tok/s 就是在这条路径下跑出来的。
- **sm_86 架构差异**：3080 Ti 没有 sm_120 的 FP4 张量核；脚本默认 `kv=seal2` 已在 sm_86 验证稳定。`IQ4_XS` 权重在部分社区反馈里缺少 device MoE tail 优化，若换用 `IQ4_XS` 模型后速度不如本模型的 `UD-Q4_K_XL`，属于模型量化格式差异而非脚本问题。
- **锁页内存占用高（约 35–40 GB）**：这是“权重+PLE 放内存”方案的设计使然。96G 内存机器充裕，但跑之前建议关掉特别吃内存的其它大模型服务；脚本已把 `SEPPIA_HOST_PIN_LIMIT_MB` 设为 `65536` 并把 `kv-host-budget` 限在 `2gb`，防止撞 Windows 锁页上限。
- **DFlash2 方案（方案 2–4）尚未做本机 GPU 实测对比**：DFlash2 权重（790 MB）已下载到 `E:\seppia\dflash2-qwen4\`，方案 2–4 的参数映射经 `seppia plan` 确认全部 `FEASIBLE`（专家槽规划约 4057–4104 槽，优于纯 MTP 的约 3522 槽），但按你的要求提前停止了 GPU 压测，未跑出 DFlash2 各方案在本机的真实 tok/s。默认方案仍是实测验证过的方案 1（MTP `k=7`）；选 2–4 后如体感不如方案 1，双击脚本改回选 1 即可（已生成的 `seppia-run\seppia-qwen4-launch.bat` 只是上次选择的快照，重跑脚本会更新）。
- **草稿器对比实测片段（已停止的压测中已跑完部分）**：在 128K、`kv=seal2` 配置下，`--drafter auto` 会解析成 `MTP-1 (q4)` 而非 `MTP-3`，多轮 decode 加权均值只有约 **99.7 tok/s**，低于纯 `mtp k7` 的约 **120.2 tok/s**；冷 prefill（2 万 token 约 16 秒、4.3 万 token 约 30 秒）在各草稿器下基本一致（约 1250–1400 tok/s，瓶颈在主模型权重流式读取而非草稿器）。
- **多轮前缀缓存失配风险（`reuse=none` 全量重算）**：实测中当客户端回传历史消息时省略了上一轮的 `reasoning_content`（思考段）或改写历史中间内容，Seppia 会把整段 KV 丢掉重算（`reuse=none`、`kv-shrink -> 1/128 pages`），在 12 万 token 上下文单次全量重预填耗时可达 80 秒左右；若客户端能保留/回传 `reasoning_content` 或请求带 `reasoning_effort: "none"`（或在菜单/环境变量里把默认思考强度 `effort` 设为 `none`），命中 `reuse=extend` 时增量预填仅需零点几秒。这是你接 agent 客户端时若感到“prefill 慢”首先要排查的点（并发本已为 1，`batch.max=1`）。
- **权重文件来源说明**：`E:\seppia\dflash2-qwen4\model.safetensors` 从 `hf-mirror.com` 拉取（大小 790,326,352 B 与 HF API 元数据一致，未额外核对第三方发布的 sha256）。若不用 DFlash2 方案，删除该目录不影响启动器默认 `mtp k7` 运行（删后选 2–4 会提示手动给路径或回车回退 MTP）。
- **回退默认参数**：所有 `SEPP_*` 都是单次进程环境变量，开个新 cmd 窗口不带它们运行脚本即恢复默认；生成的 `seppia-run\seppia-qwen4-launch.bat` 只是上次参数的静态快照，不会被后续运行自动改写，除非你重跑生成。
