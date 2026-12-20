# seppia-sm86

Seppia 的 **RTX 3080 20G（`sm_86`）+ 32G RAM** 特调仓库，基于上游 [sfumato-ai/seppia](https://github.com/sfumato-ai/seppia)。本仓库不是上游 README 的副本，主要记录本 fork 相对上游的改动、适配的模型架构、量化挡位和实测速度。

预编译包见 [Releases](https://github.com/snenging/seppia-sm86/releases)：

| Release | 分支 / 提交 | 版本 | 资产 |
|---|---|---|---|
| `sm86-v0.8.1-r1`（Latest） | `sm86` @ tag `sm86-v0.8.1-r1` | `seppia v0.8.1` | Windows x64 zip（`seppia.exe` + `cublasLt64_13.dll` + `cudart64_13.dll` + 许可/声明/README） |
| [`sm86-v0.8.0-r1`](https://github.com/snenging/seppia-sm86/releases/tag/sm86-v0.8.0-r1) | `sm86` @ `5f72b519` | `seppia v0.8.0` | 同上（历史版本） |
| [`dense-v0.8.0`](https://github.com/snenging/seppia-sm86/releases/tag/dense-v0.8.0) | `dense` @ `b30ded38` | Qwen3.8 dense 0.8 | 同上 |

压缩包不包含模型权重、PLE、mmproj、DFlash2；校验值见各 Release 附带的 `SHA256SUMS.txt`。

> 注：分支 HEAD `09003245` 的 MTP 自适应阈值改动尚未重新打包进 `sm86-v0.8.1-r1`；Release 压缩包内的 exe 对应 `ca4f7148`（固定阈值），从上表源码编译的 `build/v081-sm86/seppia.exe` 才包含新默认行为。

## 分支布局

| 分支 | 基线 | 用途 |
|---|---|---|
| `main` | 上游 `a227a676`（`v0.8.1` tag `ea46446f` + 3 个文档提交） | 纯上游镜像，不放本地提交 |
| `sm86`（默认） | 上游 `v0.8.1` + 1 个提交 | Qwen4-35B-A3B MoE + RTX 3080 20G sm86 特调主线 |
| `dense` | 上游 v0.7 线 + Qwen3.8 适配 | Qwen3.8-27B dense 独立产品线 |

`dense` 不并入 `sm86`：上游 v0.8 的 `src/models/qwen35` 是 Qwen3.5/3.6 MoE（GGUF arch `qwen35`），而 Qwen3.8-27B dense 的 GGUF arch 名同样是 `qwen35`，直接合入会与 `qwen38` probe 冲突；两条线保持独立，未来需要时另开移植分支。上游 `v0.8.1` 没有改动 `src/models/qwen38`。

---

## 对上游做的改动

### `sm86` 分支：v0.8.1 + 1 个 sm86 补丁提交

v0.8.1 上游已合并我们此前在 v0.8.0 分支做的两个规划器补丁：

- `981a63f6`（#417）加入 20 GB 显存 + 32 GB Windows 内存 host-budget 层打包、`fetch_scratch_slots=0`、persistent LRU `min_live_slots` 下限、`elastic_full`、DFlash2 `lm_head` 分块，并关闭了我们之前报的 #390；`test_host_budget_layer_packing_20g_win_32g_ram` 直接覆盖 20G/32G Windows 场景。
- `08cd4f2c`（#349）修复 sparse prefill 非确定性（SealKV）。
- `08b170af`（#397）、`42c6b00a`（#379）、`f0aaf5fb`（#418）带来 Qwen4 动态 4K prefill chunk、sm_86 INT8 HC cache/128-reg sparse i8tc、QSA INT8-TC prefill、PLE tree verify 等改进。

因此 v0.8.1 分支不再重贴旧的 `a3f10b72`（hybrid MoE spill 规划器）和 `5f72b519`（fetch-scratch LRU 合并）；只保留一个移植提交：

| 改动 | 内容 | 关键点 |
|---|---|---|
| PLE-direct CUDA Graph | 非 UVA 的 `--ple-io direct` 下，Qwen4 batch / spec decode 仍允许捕获和 replay CUDA Graph | 上游 #418 只给 PLE tree verify 加了 copy stream；普通 batch/spec 图门控仍是 `!has_ple || use_uva_ple`，本地补丁仍需要 |
| DFlash2 codebook 覆盖 | 新增 `SEPPIA_DFLASH2_CODEBOOK_QUANT=int4\|int8\|bf16`，写入 `Settings::codebook_format` 并适配 `src/models/common/dflash2/load.cpp` 新路径 | 上游 v0.8.1 无此覆盖；int4 仍要求 `selector_rank % 128 == 0` |

运行参数层面的适配（不改代码）：

- `SEPPIA_PRUNED_UNEMBED=0` 仍能省约 0.25 GiB 静态显存；`--vram-reserve 512mb` 是 v0.8.1 的稳健默认。
- v0.8.1 恢复 `--vision PATH` 空格写法，同时保留 `--vision-path PATH`；不要传旧 `--moe-host-mb 1536`。
- v0.8.1 默认规划器会挂 16–18 个 host 层（pinned host 6.5–7.8 GiB），换取更高的每层专家命中率；如果更在意主机内存余量，可加 `--moe-host-budget 4G`，回到 9 个 host 层 / 4.11 GiB pinned host，实测吞吐约低 3%。
- v0.8.1 的 Wave 2C hybrid CPU-in-place SpillMoe（#393/#398/#399）只接受 `mxfp4 + row_major` 专家；Qwen4 GGUF IQ4_XS/IQ3_S 仍走 `spill_mode=gpu / expert_backing=pinned_ram`，吃不到 CPU miss compute 加速。

### `dense` 分支：Qwen3.8-27B dense（基于 v0.7.0）

相对 v0.7 vendored 基线（`3e4ed5d9`）约 70 个文件 `+12,046 / -171`，其中 `src/models/qwen38` 为 11 个新文件，注册 family 为 `ArchFamily::qwen38`。

- 文本专用、全权重驻留 VRAM 的 Qwen3.8-27B dense 路径（GGUF arch `qwen35`）
- GGUF 权重加载：`bf16/f16/f32`，以及 `q4_k / q5_k / q6_k / iq4_xs / iq3_s / iq2_xxs / iq2_xs / iq2_s / q2_0`
- 支持 Ternary Q2_0 的 Prism Hadamard 元数据（`prism.hadamard.version` 1/2，block 1024，归一化 Sylvester–Walsh 变换）
- KV 全 VRAM：`bf16 / fp8 / seal4 / seal42 / seal3 / seal2`；SealKV prefill 带持久 unpack 缓存（多 chunk prompt）
- 投机解码（仅 greedy）：外部 DFlash2 drafter（int4 block 8，tap layers `[5,19,33,47,61]`，约 1.1 GiB 预留）或内置 native MTP（`blk.64`，默认最多 7 tokens）
- 默认权重排布为 raw row-major（`QWEN38_S8TC=1` 可切回 `s8tc_16x32` repack，但会多占约 4 GiB 显存）
- `--prefill-chunk` 默认 2048，范围 `[32, 8192]`；按实测峰值预算 arena
- 限制：不支持 raw `q8_0`；不支持 HF safetensors / EXL3；纯文本，不含视觉
- 已知限制：DFlash2 / MTP 的 greedy 投机解码与 plain decode 并非逐 token 完全一致（首次分歧 16–105 token，batched verify kernel 非 bit-identical），详见 [docs/QWEN38.md](https://github.com/snenging/seppia-sm86/blob/dense/docs/QWEN38.md) 与 [docs/SPEC_ALIGNMENT.md](https://github.com/snenging/seppia-sm86/blob/dense/docs/SPEC_ALIGNMENT.md)

---

## 适配的模型架构

| 分支 | 模型 | 架构要点 | 执行方式 |
|---|---|---|---|
| `sm86` | Qwen4-35B-A3B MoE | 40 层 MoE；外部 Q4 PLE 表；DFlash2 草稿 / 原生 MTP | 上游 v0.8.1 kernel；统一 R4 规划器 + `spill_mode=gpu` 的 host-backed 专家缓存 |
| `dense` | Qwen3.8-27B dense（GGUF arch `qwen35`） | 64 层 = 48 Gated DeltaNet + 16 gated full-attention（interval 4）；hidden 5120；FFN 17408 dense SwiGLU；vocab 248320；GDN 16 QK / 48 V heads、head_dim 128、conv_k 4；full attention 24 Q / 4 KV heads、head_dim 256、Q+gate 交错、per-head QK RMSNorm、partial RoPE（rotary_dim 64，theta 1e7） | 文本专用、全权重驻留 VRAM；seal 系列 KV；DFlash2 或 native MTP 投机解码 |

---

## 量化挡位

### Qwen4-35B-A3B（`sm86`）

| 项 | 实测 / 推荐挡位 | 说明 |
|---|---|---|
| 模型权重 | `UD-IQ4_XS`（主推）；`GSQ-RCO-IQ3_S`（混合格式） | IQ4_XS 使用分片命名 GGUF（本机用无分片后缀单文件硬链接指向 shard 00001 加载）；IQ3_S 为 mostly iq3_s + iq3_xxs/iq1_m/iq2_xxs/iq2_xs/iq2_s/q4_k 混合层 |
| KV cache | `kv=seal4` | 本分支实测组合 `--quant kv=seal4,draft=int4,vision=int8`；v0.8.1 新增 `q8_0` 别名；其他上游档位未重新标定 |
| 草稿模型 | DFlash2，`draft=int4`，`--draft-tokens 7`；或内置原生 MTP `--drafter mtp --draft-tokens 7` | `SEPPIA_DFLASH2_CODEBOOK_QUANT=int4\|int8\|bf16` 可覆盖 DFlash2 codebook 量化；`--drafter none` 为无草稿模式 |
| 视觉权重 | `vision=int8` + `--vision dynamic` 层流式 | mmproj BF16 外置 |
| 静态 VRAM | `SEPPIA_PRUNED_UNEMBED=0` + `--embed-host` + `--vram-reserve 512mb` | v0.8.1 默认布局：无草稿 17/40 host 层、DFlash2 16/40、MTP 17/40；`--vram-reserve 384mb` 可再快约 2–3% 但更紧 |

### Qwen3.8-27B dense（`dense`）

| 项 | 支持 / 实测挡位 | 说明 |
|---|---|---|
| 模型权重格式 | `bf16 / f16 / f32`；`q4_k / q5_k / q6_k / iq4_xs / iq3_s / iq2_xxs / iq2_xs / iq2_s / q2_0` | 实测模型：IQ4_XS（FIT-13.5G）、Orca GSQ-RCO IQ3_XXS-v2.1、Ternary Q2_0-mtp；raw `q8_0` 拒绝 |
| KV cache | `bf16 / fp8 / seal4 / seal42 / seal3 / seal2` | 兼容别名：`int8`、`k8v4` → `fp8`；`int4`、`fp4`、`tq4` → `seal4`；`tq3` → `seal3` |
| 投机解码 | DFlash2 外部 drafter（int4）或内置 native MTP（1–7 tokens） | 仅 greedy 路径；可用 `QWEN38_NO_SPEC=1` / `--drafter none` 关闭 |
| 权重排布 | 默认 raw row-major；`QWEN38_S8TC=1` 可启用 `s8tc_16x32` repack | repack 会额外占用约 4 GiB，20G 卡上可能挤占 KV/草稿空间 |

---

## 测试速度

测试环境：**RTX 3080 20G（sm_86）/ Windows 11 / 32 GB RAM / CUDA 13.3 / 驱动 621.47**。除非另注，v0.8.1 数据来自同口径实测（`temperature=0.7`、`top_p=0.95`、`max_tokens=5000`、`seed=12345`；prefill 为 greedy `max_tokens=1`；`--ctx 262144 --prefill-chunk 4096 --ple-io direct --vram-reserve 512mb`，`SEPPIA_PRUNED_UNEMBED=0`）。

### `sm86` — Qwen4-35B-A3B IQ4_XS（v0.8.1 vs v0.8.0）

| 配置 | 布局 / pinned host | 写作 tok/s（ms/round, accept） | 代码 tok/s（ms/round, accept） | Prefill 8K / 16K / 32K tok/s |
|---|---|---:|---:|---:|
| v0.8.1 无草稿 | 17/40 host，241/256 slots ×17，6.57 GiB VRAM / 7.36 GiB host | 119.6（8.36 ms） | 127.8（7.82 ms） | 7157 / 7786 / 7335 |
| v0.8.1 DFlash2 k=7 | 16/40 host，223/256 slots ×16，5.69 GiB VRAM / 6.95 GiB host | 89.3（22.60 ms, 1.02） | 271.8（19.59 ms, 4.33） | 6901 / 7459 / 7178 |
| v0.8.1 原生 MTP k=7（固定阈值） | 17/40 host，218/256 slots ×17，5.94 GiB VRAM / 7.36 GiB host | 114.5（16.92 ms, 0.94） | 246.0（20.01 ms, 3.92） | 6405 / 6981 / 6466 |
| v0.8.1 原生 MTP k=7 + 自适应阈值（分支 HEAD `09003245`，默认） | 16/40 host，215/256 slots ×16（kv-grow 后 203/256），5.50 GiB VRAM / 6.95 GiB host | **124.4**（15.71 ms, 0.95） | **250.2**（19.93 ms, 3.99） | —（本轮只复测 decode） |
| v0.8.0 无草稿（历史基线） | 6/40 host，162/256 slots ×6，2.89 GiB host | 124.0（8.06 ms） | 128.6（7.78 ms） | 7943 / 8479 / 8256 |
| v0.8.0 DFlash2 k=7（历史基线） | 9/40 host，165/256 slots ×9，4.11 GiB host | 102.8（17.15 ms, 0.75） | 248.4（18.57 ms, 3.61） | 7537 / 8055 / 7870 |
| v0.8.0 原生 MTP k=7（历史基线） | 9/40 host，163/256 slots ×9，4.11 GiB host | 118.1（16.95 ms, 1.00） | 220.8（20.98 ms, 3.63） | 5409 / 6401 / 6069 |

- v0.8.1 对 **DFlash2 代码** 提升到 271.8 tok/s（vs v0.8.0 248.4，+9.4%），原生 MTP 固定阈值下代码 246.0（+11.4%）；写作场景 DFlash2 回退到 89.3（v0.8.0 102.8，因每轮验证成本上升/接受率变化），无草稿与 prefill 比 v0.8.0 低约 3–9%（默认布局 host 层从 6–9 增至 16–17）。
- **分支 HEAD `09003245`（未进 `sm86-v0.8.1-r1` 压缩包）新增 MTP 自适应置信度阈值（默认开启）**：按上一轮 `accepted / proposed` 的 EWMA 动态收紧 `tau_`（上限 0.9，只收紧不放宽）；同二进制 A/B 写作 `114.8 → 124.4 tok/s`（+8.4%）、代码 `248.3 → 250.2 tok/s`（+0.8%）。`SEPPIA_MTP_ADAPT_TAU=0` 回退固定阈值，`SEPPIA_MTP_ADAPT_TARGET`（默认 0.55）与 `SEPPIA_MTP_ADAPT_GAIN`（默认 0.6）可调。
- 显存紧时 v0.8.1 仍会 `clamped prefill_chunk 4096 -> 2048`；`--vram-reserve 256mb` 仍会导致 8K/16K/32K prefill 退化到 1.4k/1.1k/0.85k，**不要用**；`--vram-reserve 384mb` 在旧固定阈值 MTP 下代码 252.9 tok/s（+2.8%），但 VRAM 峰值 19.91 GiB、pinned host 7.76 GiB，作为可选激进配置。
- 主机内存：v0.8.1 默认 Argus 实测 decode 期间 `memUsed` 约 19.0–20.0 GiB（v0.8.0 约 17.2–17.8 GiB），仍低于 32G；更省内存可加 `--moe-host-budget 4G`（9/40 host 层、4.11 GiB pinned host，吞吐约再低 3%）。
- 原生 MTP 在 v0.8.1 上游仍是固定 `tau`；本分支只改了自适应阈值，`run_adaptive_tail` 的逐 step D2H 同步、页锁主机专家 PCIe 搬运和串行 draft 链未改，仍是后续优化空间。DFlash2 / MTP 的 greedy 投机解码与 plain decode 不是逐 token bit-identical。
- Argus 实测：无草稿整卡 86.0–90.3%、进程 79.2–88.1%；DFlash2 整卡 62.4–78.3%、进程 58.9–71.3%；旧固定阈值 MTP 整卡 72.7–75.8%、进程 66.6–73.6%；**自适应阈值 MTP** 写作整卡 73.6%/进程 68.9%，代码整卡 77.0%/进程 74.7%，显存均值约 19.3 GiB。完整明细见 `docs/seppia_v081_sm86_migration_20261220.md` 与 `docs/seppia_v081_runtime_bottleneck_20261220.md`。

### `dense` — Qwen3.8-27B dense（RTX 3080 20G）

稳态 greedy（`temperature=0`），除非另注为 121-token prompt + 256 生成；`free VRAM` 为权重加载后、KV/arena/drafter 分配前的空闲显存。

| 模型（权重挡位） | 权重 VRAM | 加载后空闲 | 无投机 decode（bf16 / seal4） | Prefill（seal4） | 投机 decode |
|---|---:|---:|---:|---:|---:|
| IQ4_XS（FIT-13.5G） | 13,853 MiB | 4,899 MiB | 41.6 / 41.2 tok/s | 2,290 @chunk2048；2,575 @8192 | — |
| Orca GSQ-RCO IQ3_XXS-v2.1 | 9,847 MiB | 8,767 MiB | 53.9 / 53.3 tok/s | ~1,855 @8192 | DFlash2：**~131 tok/s**（96 gen，81 accepted / 13 rounds） |
| Ternary Q2_0-mtp | 7,490 MiB | 11,275 MiB | 67.4 / 67.0 tok/s | 1,724 @8192；1,481 @2048（6695 prompt） | native MTP：**79.4 tok/s**（96 gen，80 accepted / 14 rounds） |

IQ4_XS + seal4 prefill chunk 扫描（6,695-token prompt，gen=1）：`1024：2,101`、`2048：2,290`、`4096：2,502`、`8192：2,575 tok/s`（默认 2048，4096 为速度/显存折中）。

---

## 快速使用

模型权重、PLE、mmproj、DFlash2 均需自备，下载压缩包后直接使用包内 `bin\seppia.exe`（已附 CUDA 13 运行库）。

### `sm86`：Qwen4-35B-A3B（IQ4_XS + DFlash2 推荐参数）

```bat
set SEPPIA_PRUNED_UNEMBED=0
bin\seppia.exe serve <IQ4_XS.gguf> ^
  --quant kv=seal4,draft=int4,vision=int8 --embed-host ^
  --ctx 262144 --prefill-chunk 4096 ^
  --ple-path <PLE-Q4.gguf> --ple-io direct ^
  --drafter dflash2 --drafter-path <DFlash2-BF16> --draft-tokens 7 ^
  --vision dynamic --vision-path <mmproj-BF16.gguf> ^
  --vram-reserve 512mb --port 8100
```

原生 MTP：把 drafter 参数换成 `--drafter mtp --draft-tokens 7`，`--quant kv=seal4,vision=int8`。自适应阈值默认开启，`SEPPIA_MTP_ADAPT_TAU=0` 可关闭。无草稿：`--drafter none` + `--quant kv=seal4,vision=int8`。

### `dense`：Qwen3.8-27B dense

```bat
bin\seppia.exe serve <Qwen3.8-27B-dense.gguf> ^
  --quant kv=seal4 --drafter none --prefill-chunk 4096 --port 8100
```

需要 DFlash2 投机解码时加 `--drafter-path <DFlash2-BF16>`（仅 greedy）。

### 源码编译（`sm86`，v0.8.1）

环境：Windows 11 x64、VS2022 `vcvars64.bat`、CUDA 13.3、Ninja。

```bat
cmake -S . -B build/v081-sm86 -G Ninja ^
  -DCMAKE_BUILD_TYPE=Release -DSEPPIA_ENABLE_CUDA=ON ^
  -DCMAKE_CUDA_ARCHITECTURES=86 -DSEPPIA_BUILD_TESTS=OFF -DSEPPIA_BUILD_CLI=ON
cmake --build build/v081-sm86 -j 12
```

CPU 规划器单测：配置 `SEPPIA_BUILD_TESTS=ON` 后跑 `test_gpu_memory_plan`；本机 20G/32G 规划结果可用 `seppia.exe serve ... --gpu-plan` 预检。

---

## 文档与许可

- `sm86` CLI 与环境变量：[docs/CLI.md](docs/CLI.md)
- `dense` Qwen3.8 支持与性能说明：[dense:docs/QWEN38.md](https://github.com/snenging/seppia-sm86/blob/dense/docs/QWEN38.md)
- `dense` 采样对齐：[dense:docs/SPEC_ALIGNMENT.md](https://github.com/snenging/seppia-sm86/blob/dense/docs/SPEC_ALIGNMENT.md)
- 上游项目：[sfumato-ai/seppia](https://github.com/sfumato-ai/seppia)
- 许可证沿用上游 [LICENSE](LICENSE)（BUSL-1.1，含商业使用门槛条款）；预编译包同时附带 `THIRD_PARTY_NOTICES.txt`。