# seppia-sm86

Seppia 的 **RTX 3080 20G（`sm_86`）+ 32G RAM** 特调仓库，基于上游 [sfumato-ai/seppia](https://github.com/sfumato-ai/seppia)。当前 `sm86` 是唯一主线（上游 `v0.8.2` + Qwen3.8 dense 定制），同时支持 **Qwen4-35B-A3B MoE** 与 **Qwen3.8-27B dense**；`dense` 分支已冻结为历史参考。

预编译包见 [Releases](https://github.com/snenging/seppia-sm86/releases)：

| Release | 分支 / 提交 | 版本 | 说明 |
|---|---|---|---|
| `sm86-v0.8.1-r1`（Latest） | `sm86` @ tag `sm86-v0.8.1-r1` | `seppia v0.8.1` | 历史正式包；Windows x64 zip（`seppia.exe` + CUDA 运行库 + 许可/README） |
| [`sm86-v0.8.0-r1`](https://github.com/snenging/seppia-sm86/releases/tag/sm86-v0.8.0-r1) | `sm86` @ `5f72b519` | `seppia v0.8.0` | 历史版本 |
| [`dense-v0.8.0`](https://github.com/snenging/seppia-sm86/releases/tag/dense-v0.8.0) | `dense` @ `b30ded38` | Qwen3.8 dense 0.8 | 历史版本 |

压缩包不包含模型权重、PLE、mmproj、DFlash2；校验值见各 Release 附带的 `SHA256SUMS.txt`。当前 `sm86` 工作区已升级到上游 `v0.8.2`（`dc0c076`）并合入 Qwen3.8，尚未重新打包为 Release。

## 分支布局

| 分支 | 基线 | 用途 |
|---|---|---|
| `main` | 纯上游镜像 | 不落本地提交 |
| `sm86`（默认，唯一主线） | 上游 `v0.8.2` + Qwen3.8 dense 适配 | Qwen4-35B-A3B MoE + Qwen3.8-27B dense + RTX 3080 20G sm86 特调 |
| `dense` | 历史冻结 | 仅作 Qwen3.8 早期参考，不再合入或维护 |

`sm86` 中 Qwen3.8 专属代码隔离在 `src/models/qwen38/`；共享内核/规划器改动必须同时回归 Qwen3.8 与 Qwen4，吞吐波动控制在 ±3% 内。

## 对上游做的改动

### 上游 v0.8.2（`dc0c076`）合入内容

- 统一弹性 VMM / 显存规划、混合批公平性、kv-grow admission。
- 通用 ConsensusSuffix、更宽的 Tree-DFlash2、自适应 MTP、自动投机预算。
- DFlash2 per-layer KV ring / no-RoPE layer 支持、GGUF DFlash2 loader。
- dense S8TC 分块重打包、QSV/量化内核修复、serve/tokenizer/parser 增强。
- 版本号升至 `v0.8.2`。

### Qwen3.8-27B dense 集成能力（`sm86`）

- GGUF 权重加载：`bf16 / f16 / f32`、`q4_k / q5_k / q6_k / iq4_xs / iq3_s / iq2_xxs / iq2_xs / iq2_s / q2_0`；不支持 raw `q8_0`、HF safetensors、EXL3。
- 文本 + 多模态：外置 `mmproj-BF16.gguf`；`--no-vision` 走纯文本。
- KV：`bf16 / fp8 / seal4 / seal42 / seal3 / seal2`；`--embed-host on` 把词嵌放到主机锁页内存，Q4_K_M 省约 684 MiB 专用显存、速度损失约 0.2%。
- 投机解码（仅 greedy）：`none`、内置原生 MTP、外部 DFlash2（int4）、`MTP+suffix`、`DFlash2+suffix`。suffix 宽轮最多 128 行；`SEPPIA_MTP_SUFFIX=0` / `SEPPIA_DFLASH2_SUFFIX=0` 可分别关闭。
- 原生 MTP 逐 token 置信度早停：对齐上游 Qwen4 的 top-8 峰值概率累乘策略，默认 `tau=0.65`（短名单生效时），低于阈值即停止扩展草稿链但至少保留 1 个草稿；`QWEN38_MTP_CONF` 可调阈值（`0` 关闭），`QWEN38_MTP_CONF_ADAPT=1` 可启用上游式 EWMA 自适应阈值。
- 加载阶段优化：DFlash2 / 无草稿模式跳过 Q4_K_M 内嵌的 `blk.64` MTP 权重（约 430 MiB）；`--drafter none` 不预留 MTP KV。
- 主机 RAM 多前缀快照：按前缀 hash 保存 KV/GDN/conv 状态，命中时异步恢复；支持 `checkpoint_splits`、图像 digest 校验和 `cache_isolation=off`（ZDR 不复用前缀）。
- 磁盘 L3 KV + `warmup`：`--kv-disk DIR` 持久化前缀快照，serve 可直接恢复。
- 结构化约束：JSON schema / grammar bitmask 接入采样；开启约束时自动关闭投机解码。
- Qwen3.8 已遵守 `--vram-reserve`（默认 512 MiB；DFlash2 草稿路径最低仍保留 1100 MiB 语义）。
- 静态 folded LoRA：`--lora PATH[:SCALE]` 加载期折叠，支持 HF/PEFT 与 GGUF 键名映射；**不支持动态 LoRA**（构造器明确拒绝 `LoraMode::dynamic`）。
- 限制：单槽单请求；不支持 `sleep_to_ram`；不支持独立 suffix / dspark / MTP+DFlash2 同时工作；DFlash2 仅支持外部 BF16/int4 权重目录，不接受 GGUF 草稿。

### sm86 本地补丁

- PLE-direct CUDA Graph：非 UVA 的 `--ple-io direct` 下，Qwen4 batch / spec decode 仍可捕获和 replay CUDA Graph。
- DFlash2 codebook 覆盖：`SEPPIA_DFLASH2_CODEBOOK_QUANT=int4|int8|bf16`。
- 宽轮 GDN 回放修复：按来源（窄轮/宽轮）分别从设备/主机 stash 提交已接受行，避免宽轮 accepted ≤8 时误用旧窄轮设备暂存。
- Windows CPU 测试修复：无 symlink 权限时回退复制覆盖；`tier_disk` 损坏校验偏移更新到 token 数据区。
- 长上下文显存优化：单 token decode arena 64→32 MiB；`--ctx >= 49152` 且未显式设置 `SEPPIA_DFLASH2_HOST_CODEBOOKS` 时，DFlash2 62.5 MiB selector codebooks 自动放主机锁页内存；宽前缀 logits 缓冲 32→8 行。Q4_K_M + seal4 + DFlash2 现可开满 64K（chunk 512）。

## 适配的模型架构

| 模型 | 架构要点 | 执行方式 |
|---|---|---|
| Qwen4-35B-A3B MoE | 40 层 MoE；外部 Q4 PLE 表；DFlash2 草稿 / 原生 MTP / 视觉 | 上游 v0.8.2 kernel；统一 R4 规划器 + `spill_mode=gpu` host-backed 专家缓存 |
| Qwen3.8-27B dense（GGUF arch `qwen35`，注册为 `qwen38`） | 64 层 = 48 Gated DeltaNet + 16 gated full-attention（interval 4）；hidden 5120；FFN 17408 dense SwiGLU；vocab 248320；GDN 16 QK / 48 V heads、head_dim 128、conv_k 4；full attention 24 Q / 4 KV heads、head_dim 256、Q+gate 交错、per-head QK RMSNorm、partial RoPE（rotary_dim 64，theta 1e7） | 文本专用/多模态，全权重驻留 VRAM，seal 系列 KV，MTP / DFlash2 / suffix hybrid 投机 |

## 量化挡位

### Qwen4-35B-A3B

| 项 | 实测 / 推荐挡位 | 说明 |
|---|---|---|
| 模型权重 | `UD-IQ4_XS`（主推）；`GSQ-RCO-IQ3_S`（混合格式） | IQ4_XS 使用分片命名 GGUF；IQ3_S 为 mostly iq3_s + iq3_xxs/iq1_m/iq2_xxs/iq2_xs/iq2_s/q4_k 混合层 |
| KV cache | `kv=seal4` | 实测组合 `--quant kv=seal4,draft=int4,vision=int8` |
| 草稿模型 | DFlash2，`draft=int4`，`--draft-tokens 7`；或内置原生 MTP `--drafter mtp --draft-tokens 7` | `--drafter none` 为无草稿模式 |
| 视觉权重 | `vision=int8` + `--vision dynamic` 层流式 | mmproj BF16 外置 |
| 静态 VRAM | `SEPPIA_PRUNED_UNEMBED=0` + `--embed-host` + `--vram-reserve 512mb` | v0.8.1 默认布局：无草稿 17/40 host 层、DFlash2 16/40、MTP 17/40 |

### Qwen3.8-27B dense

| 项 | 支持 / 实测挡位 | 说明 |
|---|---|---|
| 模型权重格式 | `q4_k / q5_k / q6_k / iq4_xs / iq3_s / iq2_xxs / iq2_xs / iq2_s / q2_0`；`bf16 / f16 / f32` | 实测 `Qwen3.8-27B-CRACK-Q4_K_M.gguf`、`CRACK-IQ4_XS.gguf` 等 |
| KV cache | `bf16 / fp8 / seal4 / seal42 / seal3 / seal2` | 别名：`int8`/`k8v4`→`fp8`，`int4`/`fp4`/`tq4`→`seal4`，`tq3`→`seal3` |
| 投机解码 | 原生 MTP（1–7 tokens）或外部 DFlash2（int4），各自可叠加 suffix | 仅 greedy；`--drafter none` 关闭全部投机 |
| 权重排布 | 默认 raw row-major；`QWEN38_S8TC=1` 启用 `s8tc_16x32` repack | repack 额外占约 4 GiB，20G 卡需注意余量 |
| 上下文建议 | 代码/短上下文：`ctx 4096 + DFlash2 + chunk 1024`；长上下文 MTP：`ctx 32768 + MTP + chunk 2048`；长上下文 DFlash2：`ctx 65536 + DFlash2 + chunk 512` | Q4_K_M + seal4：MTP 实测 32K；DFlash2 实测 64K（需 `--embed-host on`，长上下文自动 host codebooks；52K token 提示词预填充正常） |

## 测试速度

测试环境：**RTX 3080 20G（sm_86）/ Windows 11 / 32 GB RAM / CUDA 13.3 / 驱动 621.47**。

### Qwen3.8-27B Q4_K_M（v0.8.2 实测）

- 代码 bench 口径：`--suite code --bench-dir build/v081-sm86/bench-code-cleanup --effort low --quant kv=seal4 --limit 1 --runs 1 --tokens 512 --embed-host on --no-vision`。
- `sm86` 当前 HEAD（含宽轮 GDN 修复）MTP+suffix k=7，`ctx=32768, chunk=2048` 与合并前基线 `03203b1a`（v0.8.1）交替 3 组：

| 二进制 | decode tok/s（3 次） | 均值 | tok/verify | GPU util 均值 | 功耗均值 | VRAM 峰值 | 共享显存峰值 | 主机内存峰值 |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| 合并前 v0.8.1 `03203b1a` | 63.2 / 58.8 / 57.3 | 59.77 | 3.44 | 76.5% | 216.7 W | 18,310 MiB | 1,960 MiB | 13.82 GiB |
| 当前 v0.8.2 | 61.3 / 59.8 / 60.2 | **60.43** | 3.50 | 73.5% | 209.7 W | 18,298 MiB | 1,959 MiB | 13.69 GiB |

- 结论：当前比合并前基线 **+1.1%**，在单次运行 57–64 tok/s 的波动范围内；之前 64.0 vs 60.8 的差异是单次运行波动，不是上游合并回退。
- 同口径历史单次结果：MTP k=7 `ctx=4096` 约 61.2 tok/s / 3.25 tok/verify；DFlash2 k=7 `ctx=4096, chunk=1024` + suffix 修复后单次 **83.7 tok/s / 4.29 tok/verify**（合并前同口径 83.0 / 4.41；合并刚完成时单次跑出 94.9 / 5.06，属于单次波动）；无草稿约 37.9 tok/s。
  - DFlash2 该次资源实测：Argus 整进程 GPU 均值 53.76%、显存峰值 18,735 MiB、CPU 均值 8.59%、主机内存峰值 12.52 GiB；nvidia-smi 解码窗口 GPU 均值 66.05%、功耗 172.7 W、温度 32.4°C、显存峰值 18,725 MiB；WMI 共享显存峰值 1,969 MiB。
- 正确性：4 个 prompt（Python、JSON、重复文本、LRU 代码）在无草稿、MTP+suffix、DFlash2+suffix 三模式下生成的 `token_ids` 全部逐位一致。
- v0.8.2 P2 MTP 置信度早停 A/B（同口径，交替 3 组）：关闭 `64.8 / 64.7 / 64.7`（均值 **64.73** tok/s，3.50 tok/verify）；默认 `tau=0.65` `68.5 / 68.5 / 68.5`（均值 **68.50** tok/s，+5.8%，3.36 tok/verify）。开启时 nvidia 显存峰值 18,297 MiB、功耗均值 210.1 W、Argus CPU 均值 8.31%、主机内存峰值 12.73 GiB。
- v0.8.2 P2 DFlash2 64K：`ctx=65536, chunk=512, kv=seal4, --embed-host on` 启动通过；实际 59,796 token 长提示词预填充 108.0 s（553.6 tok/s），nvidia 显存峰值 19,583 MiB、共享显存峰值 2,028 MiB、GPU 均值 96.13%、功耗 228.7 W、Argus CPU 3.42%、主机内存峰值 12.77 GiB。4K DFlash2 回归 83.3 tok/s / 4.29 tok/verify（此前 83.7 / 4.29，无回退）。详见 `docs/qwen38_v082_p2_validation_20261221.md`。
- 资源明细：A/B 原始日志/JSON 位于 `seppia-sm86/build/v081-sm86/p1-ab-mtp-*.{log,json,res.json}`；显存峰值约 18.3 GiB，主机内存峰值约 13.7–13.8 GiB，32G 内存有充足余量。
- 词嵌主机内存 A/B：`--embed-host on` 相比 off 专用显存下降约 684 MiB，MTP/DFlash2 decode 约 -0.2%，4K prefill 约 -1.0%（详见 `docs/qwen38_q4km_code_bench_20261220.md`）。

### Qwen4-35B-A3B IQ4_XS（v0.8.2 smoke 回归）

`--suite smoke --ctx 4096 --tokens 512 --limit 1 --runs 1 --no-vision --embed-host`，模型 `Qwen4-35B-A3B-Uncensored-Heretic-v3-UD-IQ4_XS.gguf` + `Qwen4-35B-A3B-PLE-Q4.gguf`：

| 配置 | chat tok/s | code tok/s | tok/verify（chat / code） | VRAM |
|---|---:|---:|---|---:|
| 无草稿 | 134.6 | 136.2 | - | 19.82–19.88 GiB |
| DFlash2 k=7 | 176.9 | 188.2 | 3.87 / 3.71 | 19.78–19.80 GiB |
| 原生 MTP k=7 | 179.5 | 236.0 | 2.78 / 3.41 | 19.86 GiB |

同模型 v0.8.1 旧 smoke：无草稿 130.4 / 140.2，DFlash2 168.4 / 175.7，MTP 182.1 / 202.7 tok/s；v0.8.2 未出现回退（代码 DFlash2/MTP 提升）。

### Qwen4 历史基准（v0.8.1 vs v0.8.0）

测试口径：`temperature=0.7, top_p=0.95, max_tokens=5000, seed=12345`；`--ctx 262144 --prefill-chunk 4096 --ple-io direct --vram-reserve 512mb`，`SEPPIA_PRUNED_UNEMBED=0`。

| 配置 | 布局 / pinned host | 写作 tok/s | 代码 tok/s | Prefill 8K / 16K / 32K tok/s |
|---|---|---:|---:|---:|
| v0.8.1 无草稿 | 17/40 host，6.57 GiB VRAM / 7.36 GiB host | 119.6 | 127.8 | 7157 / 7786 / 7335 |
| v0.8.1 DFlash2 k=7 | 16/40 host，5.69 GiB VRAM / 6.95 GiB host | 89.3 | 271.8 | 6901 / 7459 / 7178 |
| v0.8.1 MTP k=7 + 自适应阈值 | 16/40 host，5.50 GiB VRAM / 6.95 GiB host | 124.4 | 250.2 | — |
| v0.8.0 DFlash2 k=7（历史） | 9/40 host，4.11 GiB host | 102.8 | 248.4 | 7537 / 8055 / 7870 |

## 快速使用

模型权重、PLE、mmproj、DFlash2 均需自备；编译产物位于 `build/v081-sm86/seppia.exe`。

### Qwen4-35B-A3B（IQ4_XS + DFlash2 推荐参数）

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

原生 MTP：把 drafter 参数换成 `--drafter mtp --draft-tokens 7`，`--quant kv=seal4,vision=int8`。无草稿：`--drafter none`。

### Qwen3.8-27B dense

```bat
rem 长上下文 + MTP（Q4_K_M 实测 32K + seal4 可启动）
bin\seppia.exe serve <Qwen3.8-27B-CRACK-Q4_K_M.gguf> ^
  --quant kv=seal4 --drafter mtp --draft-tokens 7 ^
  --ctx 32768 --prefill-chunk 2048 --embed-host on --no-vision ^
  --vram-reserve 512mb --port 8100
```

DFlash2 短上下文（速度优先，≤4K）：

```bat
bin\seppia.exe serve <Qwen3.8-27B-CRACK-Q4_K_M.gguf> ^
  --quant kv=seal4 --drafter dflash2 --drafter-path <Qwen3.8-27B-DFlash2-BF16> ^
  --draft-tokens 7 --ctx 4096 --prefill-chunk 1024 --embed-host on --no-vision ^
  --vram-reserve 512mb --port 8100
```

`--drafter none` 走无草稿；需要多模态时去掉 `--no-vision --vision-path <Qwen3.8-27B-mmproj-BF16.gguf>`；`--lora <adapter>` 仅支持静态 folded 模式。

### 源码编译与回归（`sm86`，v0.8.2）

环境：Windows 11 x64、VS2022 `vcvars64.bat`、CUDA 13.3、Ninja。

```bat
cmake -S . -B build/v081-sm86 -G Ninja ^
  -DCMAKE_BUILD_TYPE=Release -DSEPPIA_ENABLE_CUDA=ON ^
  -DCMAKE_CUDA_ARCHITECTURES=86 -DSEPPIA_BUILD_TESTS=ON -DSEPPIA_BUILD_CLI=ON
cmake --build build/v081-sm86 --target seppia seppia_cpu_tests -j 8
```

回归脚本：

```powershell
pwsh E:\AID\Xengines\tools\regress.ps1
```

脚本依次构建 `seppia` + `seppia_cpu_tests`、串行跑完整 ctest、运行 Qwen3.8 无草稿/MTP+suffix/DFlash2+suffix 的 4-prompt token 一致性校验、运行 Qwen4 无草稿/DFlash2/MTP smoke；可用 `-SkipBuild`、`-SkipCpu`、`-SkipGpu`、`-SkipQwen4Mtp` 裁剪。

## 文档与许可

- `sm86` CLI 与环境变量：[docs/CLI.md](docs/CLI.md)
- 上游同步记录：`E:\AID\Xengines\docs\upstream_sync_20261221.md`
- Qwen3.8 P2 能力与对齐记录：`E:\AID\Xengines\docs\qwen38_p2_upstream_alignment_20261220.md`
- Qwen3.8 P1 合并后验证：`E:\AID\Xengines\docs\qwen38_v082_p1_validation_20261221.md`
- 维护策略：`E:\AID\Xengines\docs\dense_sm86_maintenance_strategy_20261220.md`
- 上游项目：[sfumato-ai/seppia](https://github.com/sfumato-ai/seppia)
- 许可证沿用上游 [LICENSE](LICENSE)（BUSL-1.1，含商业使用门槛条款）；预编译包同时附带 `THIRD_PARTY_NOTICES.txt`。