# seppia-sm86

Seppia `v0.8.2` 的 `sm_86` 分支，面向 RTX 3080 20G，同一二进制支持 **Qwen3.8-27B dense**（GGUF arch `qwen35`，注册为 `qwen38`）与 **Qwen4-35B-A3B MoE**。`dense` 分支已冻结为历史参考。

| 项目 | 说明 |
| --- | --- |
| 最新发布 | [`sm86-v0.8.2-r1`](https://github.com/snenging/seppia-sm86/releases/tag/sm86-v0.8.2-r1)（Windows 预编译包） |
| 平台 | Windows x64 · CUDA 13.3 · `sm_86` |
| 实机环境 | RTX 3080 20G（20479 MiB）/ 32 GB RAM / Windows 11 / 驱动 621.47 |
| 许可证 | BUSL-1.1，见 [LICENSE](LICENSE)；预编译包附带 `THIRD_PARTY_NOTICES.txt` |

## 特性

- **模型**：Qwen3.8-27B dense 与 Qwen4-35B-A3B MoE；上游 v0.8.2 的弹性 VMM、显存规划、ConsensusSuffix、Tree-DFlash2、自适应 MTP、DFlash2 per-layer KV ring 均保留。
- **Qwen3.8 量化**：GGUF `Q4_K_M` / `IQ4_XS` / `IQ3_S` / `IQ3_XXS` / `IQ2` 系列等，PrismML 三值 `PQ2_0` / `PTQ1_0` / `Q2_0`；KV 支持 `bf16` / `fp8` / `seal4` / `seal42` / `seal3` / `seal2`。
- **投机解码**：原生 MTP、DFlash2（safetensors 目录与 GGUF 草稿）、suffix hybrid，支持 `MTP+suffix` 与 `DFlash2+suffix`。
- **DFlash2 GGUF**：`--drafter-path <*.gguf>` 直接加载 `Q4_K_M` / `Q8_0` 草稿；codebook 按 `--quant draft=int4|int8|bf16` 重打包（默认 `int4`）。
- **低比特内核**：`m>=2` int8 MMA 校验路径覆盖 `IQ3_XXS` / `IQ2` 家族 / `Q2_K` / `Q3_K` / `IQ4_NL`；修复 `IQ3_XXS` s8tc 反量化与 `iq_ext` residual epilogue。
- **运行时**：多模态、OpenAI 兼容 serve、前缀 KV 复用、磁盘 L3 KV（v5）、结构化输出、folded LoRA、`logprobs`、CUDA Graph；`--ctx >= 49152` 自动将 DFlash2 codebooks 放入主机锁页内存。

## 快速开始

模型权重、PLE、mmproj、DFlash2 等均需自备。

### Qwen3.8-27B dense · 64K + MTP

```bat
bin\seppia.exe serve <Qwen3.8-27B-CRACK-IQ4_XS.gguf> ^
  --quant kv=seal4 --drafter mtp --draft-tokens 7 ^
  --ctx 65536 --prefill-chunk 2048 --embed-host on --no-vision ^
  --default-effort low --vram-reserve 512mb --port 8100
```

### Qwen3.8-27B dense · 8K + DFlash2 GGUF

```bat
bin\seppia.exe serve <Qwen3.8-27B-CRACK-Q4_K_M.gguf> ^
  --quant kv=seal4 --drafter dflash2 ^
  --drafter-path <Qwen3.8-27B-DFlash2-Q4_K_M.gguf> ^
  --draft-tokens 7 --ctx 8192 --prefill-chunk 2048 --embed-host on --no-vision ^
  --default-effort low --vram-reserve 512mb --port 8100
```

- DFlash2 也支持 `<Qwen3.8-27B-DFlash2-BF16>` 目录和 `Q8_0.gguf`。本地 `...-DFlash2-*.gguf` 文件名不在自动发现规则内，请显式传 `--drafter-path`；`--drafter auto --drafter-path <*.gguf>` 同样会识别为 DFlash2。
- 48K 上下文使用 `--ctx 49152 --prefill-chunk 1024`；无草稿用 `--drafter none`；三值模型（`PQ2_0 / PTQ1_0 / Q2_0`）跳过 DFlash2。
- 多模态：去掉 `--no-vision` 并加 `--vision-path <mmproj-BF16.gguf>`；LoRA：`--lora <adapter>` 仅支持 folded 静态模式。

### Qwen4-35B-A3B · IQ4_XS + DFlash2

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

原生 MTP：`--drafter mtp --draft-tokens 7`、`--quant kv=seal4,vision=int8`；无草稿：`--drafter none`。DFlash2 也接受 Qwen4 的 GGUF 草稿（如 `Qwen4-35B-A3B-DFlash2-Q4_K_M.gguf`）。

## 性能实测

RTX 3080 20G / Windows 11 / CUDA 13.3 / 32 GB RAM。以下为 512-token 代码纯生成，`kv=seal4`、`prefill-chunk 2048`、`embed-host on`、`no-vision`、`effort low`、`temperature 0`；括号内为 `tok/verify`。

| 模型权重 | 格式 | ctx | 无草稿 | MTP+suffix | DFlash2+suffix | 预填充 @c2048 |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Qwen3.8-27B | `Q4_K_M` | 65536 | 36.3 | 49.4 (2.82) | 显存不足 | 2119.8 |
| Qwen3.8-27B | `Q4_K_M` | 8192 | 37.7 | 68.1 (3.36) | 83.0 (4.29) | 2209.1 |
| Qwen3.8-27B | `IQ4_XS` | 65536 | 42.6 | 79.5 (3.12) | 100.9 (4.19) | 2344.9 |
| Qwen3.8-27B（Swift-1.5） | `IQ3_S` | 65536 | 49.5 | 60.5 (3.12) | 71.8 (4.41) | 2336.1 |
| Qwen3.8-27B（Swift-1.5） | `IQ3_XXS` | 65536 | 53.4 | 62.6 (3.32) | 70.9 (4.48) | 2341.4 |
| Ternary-Bonsai-2.5 | `PQ2_0` | 65536 | 66.3 | 69.7 (2.57) | 跳过 | 1597.6 |
| Ternary-Bonsai-2.5 | `PTQ1_0` | 65536 | 55.4 | 58.5 (2.70) | 跳过 | 1604.8 |
| Ternary-Bonsai-2.5 | `Q2_0` | 65536 | 65.7 | 69.9 (2.57) | 跳过 | 2220.9 |

- `Q4_K_M` 在 64K + chunk 2048 下 DFlash2 显存不足；48K + chunk 1024 可运行，4K + chunk 1024 实测 83.7 tok/s。
- `PQ2_0` / `Q2_0` 关闭 suffix 纯 MTP k7 可到 79.8 tok/s（`SEPPIA_MTP_SUFFIX=0`）；`PTQ1_0` 默认限制 MTP 草稿 ≤5 并只走窄 suffix。
- 预填充列取无草稿模式（`prefill-chunk 2048`，8,087 token 提示词）；MTP / DFlash2 模式略低约 1%–5%。

**DFlash2 草稿格式对比**（Qwen3.8 `Q4_K_M`，8K `smoke`，3 runs）：

| 草稿格式 | chat / code（tok/s） | 显存峰值 | 草稿体积 |
| --- | ---: | ---: | ---: |
| BF16 safetensors 目录 | 85.1 / 82.9 | 18606 MiB | ~3.58 GiB |
| GGUF `Q4_K_M` | 81.2 / 79.9 | 18697 MiB | ~1.07 GiB |
| GGUF `Q8_0` | 81.9 / 80.6 | 19166 MiB | ~1.92 GiB |

GGUF 草稿保留原生 `q4_k` / `q8_0` 投影矩阵，较 BF16 草稿（加载后重打包 int4 g128）慢约 3%–5%，但文件明显更小。

Qwen4-35B-A3B 回归（`ctx=4096`，IQ4_XS + PLE-Q4）：smoke 无草稿 chat/code 137.1/141.9、DFlash2 172.9/190.0 tok/s；MTP 路径回归通过。

## 当前边界

- 单槽单请求；不支持 `sleep_to_ram`、动态 LoRA、独立 `suffix` / `dspark`，或 MTP 与 DFlash2 同时工作。
- DFlash2 支持 safetensors BF16 目录和 GGUF 草稿；三值模型（`PQ2_0 / PTQ1_0 / Q2_0`）跳过 DFlash2；64K + `Q4_K_M` + DFlash2 + chunk 2048 仍受 20G 显存限制。
- 主模型不支持 raw `q8_0`、HF safetensors、EXL3；QSA indexer 未接入，按稠密 attention 回退。
- `PQ2_0` / `Q2_0` 默认 hybrid suffix 在 k=7 下会抢占 MTP 草稿，可用 `SEPPIA_MTP_SUFFIX=0` 关闭。

## 编译

环境：Windows 11 x64、VS2022 `vcvars64.bat`、CUDA 13.3、Ninja。

```bat
cmake -S . -B build/v081-sm86 -G Ninja ^
  -DCMAKE_BUILD_TYPE=Release -DSEPPIA_ENABLE_CUDA=ON ^
  -DCMAKE_CUDA_ARCHITECTURES=86 -DSEPPIA_BUILD_TESTS=ON -DSEPPIA_BUILD_CLI=ON
cmake --build build/v081-sm86 --target seppia seppia_cpu_tests -j 8
```

## 链接

- 预编译包：[Releases](https://github.com/snenging/seppia-sm86/releases)
- CLI 与环境变量：[docs/CLI.md](docs/CLI.md)
- 上游项目：[sfumato-ai/seppia](https://github.com/sfumato-ai/seppia)
- 许可证：[LICENSE](LICENSE)（BUSL-1.1，含商业使用门槛条款）