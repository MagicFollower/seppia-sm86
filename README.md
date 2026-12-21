# seppia-sm86

Seppia `v0.8.2` 的 `sm_86` 分支，额外支持 **Qwen3.8-27B dense**（GGUF arch `qwen35`，注册为 `qwen38`），同时保留 **Qwen4-35B-A3B MoE**。`dense` 分支已冻结为历史参考。

> 最新修复：`iq_ext` 多行验证内核补齐 residual epilogue，修复 `PQ2_0` / `PTQ1_0` 的 MTP 验证 logits；`PTQ1_0` 默认限制 MTP 草稿≤5 并只走窄 suffix。

### 当前边界

- 单槽单请求；不支持 `sleep_to_ram`、动态 LoRA、独立 `suffix` / `dspark` 或 MTP 与 DFlash2 同时工作。
- DFlash2 仅支持外部 BF16/int4 权重目录，不接受 GGUF 草稿；三值模型（PQ2_0 / PTQ1_0 / Q2_0）跳过 DFlash2。
- 不支持 raw `q8_0`、HF safetensors、EXL3；QSA indexer 未接入，按稠密 attention 回退。
- `PQ2_0` / `Q2_0` 默认 hybrid suffix 在 k=7 下会抢占 MTP 草稿（关闭 suffix 约 79.8 tok/s）；可用 `SEPPIA_MTP_SUFFIX=0` 关闭。

## 相对上游的主要改动

- 合入上游 `v0.8.2`（`dc0c076`）：弹性显存规划、ConsensusSuffix、Tree-DFlash2、自适应 MTP、DFlash2 per-layer KV ring / no-RoPE、dense S8TC 等。
- Qwen3.8 dense 接入：权重加载、多模态、KV、投机解码、CUDA Graph、前缀缓存与磁盘 L3 KV、结构化输出、folded LoRA、`logprobs`。
- `iq_ext` 多行 residual epilogue 修复；PTQ1_0 默认 drafts≤5 + 窄 suffix；`IQ3_XXS` / `IQ2_XXS` / `IQ2_XS` / `IQ2_S` / `Q2_K` / `Q3_K` / `IQ4_NL` 的 `m=2..8` 校验接入 int8 MMA（IQ2_XS / IQ2_S / Q2_K / Q3_K 用双 k16 半区缩放，Q2_K 另加半区 min 修正）。
- DFlash2 / 无草稿模式跳过 Q4_K_M 内嵌的 `blk.64` MTP 权重（约 430 MiB）；`--drafter none` 不预留 MTP KV。
- 长上下文显存：单 token decode arena 32 MiB；`--ctx >= 49152` 自动将 DFlash2 codebooks 放主机锁页内存；宽前缀 logits 8 行；另含 PLE-direct CUDA Graph、宽轮 GDN 回放修复、Windows CPU 测试修复、`SEPPIA_DFLASH2_CODEBOOK_QUANT=int4|int8|bf16`。
- 其他：`QWEN38_S8TC=1` 启用 `s8tc_16x32` repack（额外约 4 GiB）；suffix 宽轮最多 128 行，`SEPPIA_MTP_SUFFIX=0` / `SEPPIA_DFLASH2_SUFFIX=0` 可分别关闭。

## 实机测试环境

- GPU：NVIDIA GeForce RTX 3080 20G（20479 MiB，`sm_86`）
- 系统：Windows 11 x64 / 32 GB RAM
- 工具链：CUDA 13.3 / 驱动 621.47 / VS2022 / Ninja

## 速度测试

### Qwen3.8-27B 多量化格式代码任务测速

统一口径：`bench --suite code --limit 1 --runs 1 --tokens 512 --quant kv=seal4 --prefill-chunk 2048 --embed-host on --vram-reserve 512mb --no-vision --effort low --temperature 0`；`ctx` 见表内，MTP 为 `--drafter mtp --draft-tokens 7`，DFlash2 为 `--drafter dflash2 --drafter-path <DFlash2-BF16> --draft-tokens 7`；括号内为 `tok/verify`。预填充列取无草稿模式的 c2048 实测值，MTP / DFlash2 模式略低约 1–5%。

| 模型权重 | 格式 | ctx | 无草稿 (tok/s) | MTP+suffix (tok/s) | DFlash2+suffix (tok/s) | 预填充 tok/s @c2048 | 备注 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- |
| Qwen3.8-27B | `Q4_K_M` | 65536 | 36.3 | 49.4 (2.82) | 显存不足 | 2119.8 | 64K+c2048 下 DFlash2 放不下；4K+c1024 实测 83.7 (4.29) |
| Qwen3.8-27B | `Q4_K_M` | 8192 | 37.7 | 68.1 (3.36) | 83.0 (4.29) | 2209.1 | 8K 下三模式均可运行 |
| Qwen3.8-27B | `IQ4_XS` | 65536 | 42.6 | 79.5 (3.12) | 100.9 (4.19) | 2344.9 | 全档最快 |
| Qwen3.8-27B（Swift-1.5） | `IQ3_S` | 65536 | 49.5 | 60.5 (3.12) | 71.8 (4.41) | 2336.1 |  |
| Qwen3.8-27B（Swift-1.5） | `IQ3_XXS` | 65536 | 53.4 | 62.6 (3.32) | 70.9 (4.48) | 2341.4 |  |
| Ternary-Bonsai-2.5 | `PQ2_0` | 65536 | 66.3 | 69.7 (2.57) | 跳过 | 1597.6 | 关闭 suffix 纯 MTP k7：79.8 (2.81) |
| Ternary-Bonsai-2.5 | `PTQ1_0` | 65536 | 55.4 | 58.5 (2.70) | 跳过 | 1604.8 | 默认 drafts≤5 + 窄 suffix；关闭 suffix：58.6 (2.81) |
| Ternary-Bonsai-2.5 | `Q2_0` | 65536 | 65.7 | 69.9 (2.57) | 跳过 | 2220.9 | 关闭 suffix 纯 MTP k7：79.8 (2.81) |

- **预填充口径**：`validate --prompts prompts-ctx-sweep-8k.json --gen-tokens 1 --effort off --quant kv=seal4 --prefill-chunk 2048 --embed-host on --no-vision --vram-reserve 512mb`，`ctx` 与表内一致，提示词 8,087 token；预填充速度 = `prompt_tokens / prefill_s`。
- **修复效果**：修复前 `PQ2_0` MTP 为 41.4 tok/s（1.00 tok/verify，输出乱码），修复后恢复默认 69.7，关闭 suffix 可达 79.8；`PTQ1_0` 从 52.4 提升至默认 58.5；`IQ3_XXS` 补齐 `m>=2` int8 MMA 校验路径后，MTP 59.7→62.6，DFlash2 64.1→70.9。
- 表内为 512 token 纯生成；智能体场景的代码复用另测，速度通常低于纯生成，不混入本表。
- 原始日志位于 `build/v081-sm86/`：生成 `q38quant-*`、预填充 `prefill64-*` / `prefill-q4km-ctx8k-*`。

### Qwen4-35B-A3B 回归

v0.8.2 smoke（`ctx=4096`，模型中 `Qwen4-35B-A3B-Uncensored-Heretic-v3-UD-IQ4_XS.gguf` + `PLE-Q4.gguf`）：无草稿 chat/code 134.6/136.2 tok/s，DFlash2 k7 176.9/188.2，原生 MTP k7 179.5/236.0；相对 v0.8.1 无回退。

## 快速使用

模型权重、PLE、mmproj、DFlash2 均需自备。

### Qwen3.8-27B dense

```bat
rem 64K + MTP（IQ4_XS / 三值模型 64K 实测口径，预填充块 2048）
bin\seppia.exe serve <Qwen3.8-27B-CRACK-IQ4_XS.gguf> ^
  --quant kv=seal4 --drafter mtp --draft-tokens 7 ^
  --ctx 65536 --prefill-chunk 2048 --embed-host on --no-vision ^
  --default-effort low --vram-reserve 512mb --port 8100
```

DFlash2 短上下文（8K 实测口径）：

```bat
bin\seppia.exe serve <Qwen3.8-27B-CRACK-Q4_K_M.gguf> ^
  --quant kv=seal4 --drafter dflash2 --drafter-path <Qwen3.8-27B-DFlash2-BF16> ^
  --draft-tokens 7 --ctx 8192 --prefill-chunk 2048 --embed-host on --no-vision ^
  --default-effort low --vram-reserve 512mb --port 8100
```

`--drafter none` 走无草稿；需要多模态时去掉 `--no-vision` 并加 `--vision-path <Qwen3.8-27B-mmproj-BF16.gguf>`；`--lora <adapter>` 仅支持静态 folded 模式。`Ternary-Bonsai-2.5-27B` 的 `PQ2_0 / PTQ1_0 / Q2_0` 使用同一命令：`PTQ1_0` 自动限制 MTP 草稿≤5 并只走窄 suffix，三值模型不配 DFlash2；`PQ2_0 / Q2_0` 追求纯 MTP 速度可设 `SEPPIA_MTP_SUFFIX=0`（约 79.8 tok/s）。

### Qwen4-35B-A3B（IQ4_XS + DFlash2）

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

原生 MTP：`--drafter mtp --draft-tokens 7`、`--quant kv=seal4,vision=int8`；无草稿：`--drafter none`。

## 编译

环境：Windows 11 x64、VS2022 `vcvars64.bat`、CUDA 13.3、Ninja。

```bat
cmake -S . -B build/v081-sm86 -G Ninja ^
  -DCMAKE_BUILD_TYPE=Release -DSEPPIA_ENABLE_CUDA=ON ^
  -DCMAKE_CUDA_ARCHITECTURES=86 -DSEPPIA_BUILD_TESTS=ON -DSEPPIA_BUILD_CLI=ON
cmake --build build/v081-sm86 --target seppia seppia_cpu_tests -j 8
```

- `sm86` CLI 与环境变量：[docs/CLI.md](docs/CLI.md)
- 上游同步记录：`E:\AID\Xengines\docs\upstream_sync_20261221.md`
- Qwen3.8 PTQ1 / MTP 诊断：`E:\AID\Xengines\docs\qwen38_ptq1_mtp_diagnosis_20261221.md`
- Qwen3.8 Q4_K_M 基准：`E:\AID\Xengines\docs\qwen38_q4km_code_bench_20261220.md`
- 预填充块扫描：`E:\AID\Xengines\docs\qwen38_prefill_chunk_64k_20261221.md`
- 上游项目：[sfumato-ai/seppia](https://github.com/sfumato-ai/seppia)
- 许可证沿用上游 [LICENSE](LICENSE)（BUSL-1.1，含商业使用门槛条款）；预编译包同时附带 `THIRD_PARTY_NOTICES.txt`。
