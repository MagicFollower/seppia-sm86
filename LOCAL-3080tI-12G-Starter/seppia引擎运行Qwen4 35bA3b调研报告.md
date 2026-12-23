最近社区有一个很火的seppia引擎支持运行qwen4 35bA3b而且速度很快，现在调研一下这个仓库【https://github.com/snenging/seppia-sm86】并给出一个当前机器（3080Ti-12G + 96G内存）急速运行的方案



创建时间：2026年12月23日00:36:35

---



我先去调研这个仓库的内容和运行要求。

仓库是 `sfumato-ai/seppia` 的 sm_86 分支。我先把 README 剩余部分（性能表、当前边界、编译）读完，同时看看你本地目录里已有什么。

本地目录是空的，显卡确认是 RTX 3080 Ti（sm_86，12288 MiB，驱动 621.47）。现在去查 CLI 文档和上游设计文档里关于显存分层/专家卸载的细节，这决定 12G 怎么跑。

调研完成。以下是结论和针对你这台机器的方案。

---

## 一、仓库是什么

`snenging/seppia-sm86` 是 [`sfumato-ai/seppia`](https://github.com/sfumato-ai/seppia) 的 **sm_86 分支 fork**，一个零 Python 依赖的 C++20/CUDA 单二进制推理引擎。同一份 `seppia.exe` 同时支持 **Qwen3.8-27B dense** 和 **Qwen4-35B-A3B MoE**。

| 项       | 内容                                                         |
| -------- | ------------------------------------------------------------ |
| 最新发布 | [`sm86-v0.8.2-r1`](https://github.com/snenging/seppia-sm86/releases/tag/sm86-v0.8.2-r1)（2026-12-22），Windows 预编译包 ~496 MB |
| 构建     | CUDA 13.3、MSVC、**仅 sm_86**（你的 3080Ti 正好是 sm_86，80 SM） |
| 许可     | BUSL-1.1（年营收 $1M 以下免费，有商业门槛条款）              |
| 关键能力 | SealKV（seal2/3/4/42 KV 压缩）、弹性 CUDA VMM、投机解码（MTP / DFlash2 / suffix）、**MoE 专家 GPU LRU + 主机内存溢出**、PLE n-gram 表走主机内存、三级前缀缓存（显存/锁页内存/NVMe）、OpenAI + Anthropic 兼容 API、内置 Chat UI |

**实测数据（fork 作者，RTX 3080 20G，驱动 621.47，CUDA 13.3）**
- Qwen4-35B-A3B，ctx=4096，IQ4_XS + PLE-Q4：无草稿 **137.1 / 141.9 tok/s**（chat/code），DFlash2 **172.9 / 190.0 tok/s**
- Qwen4 的 `DFlash2-Q4_K_M.gguf` 草稿 smoke：**148.4 / 259.6 tok/s**

**上游 README 的 12 GiB 数据**（同一套 expert LRU 代码，`src/kernels/moe/cache.cu`）：`--vram-budget auto` + `kv=seal2` + `ctx=131072` 下，12 GiB 跑到 **280.9 tok/s**，LRU 命中率 83–91%，显存峰值 11.2 GiB；16 GiB 为 470.9 tok/s。主机内存下限约 16 GiB 锁页，Windows 建议 48–64 GiB。

**该 fork 的边界**：单槽单请求；**QSA indexer 未接入**（回退稠密 attention，长上下文效率弱于上游 main）；主模型只吃 GGUF（不支持 safetensors / EXL3 / raw q8_0）；三值量化跳过 DFlash2。

⚠️ 一个坑：仓库里的 `install.ps1` 里 `$Repo = "sfumato-ai/seppia"`，装的是上游包，**拿不到这个 fork 的 sm86 构建**，必须手动下 zip。

---

## 二、你的机器约束（已实测）

- **GPU**：RTX 3080 Ti，12288 MiB，**当前已被桌面 + PixPin 占 1.5 GiB → 实际可用 ~10.7 GiB**；带宽 912 GB/s（3090 是 936，很接近）
- **驱动**：621.47，CUDA UMD 13.5 ≥ 13.0 → fork 包（CUDA 13.3）直接能跑，**不用装 CUDA Toolkit**
- **CPU**：Ryzen 9 5900X，12C/24T，**Zen3 只有 AVX2，没有 AVX-512** → 溢出专家的 CPU 就地计算走 avx2 路径，别指望 CPU 兜底快，策略核心是**提高 GPU 专家命中率**
- **内存**：96 GiB → 远超 16 GiB 锁页下限；Windows 锁页上限默认 `min(50% RAM, RAM-4GiB)` ≈ 48 GiB，够用
- **磁盘**：E: 空闲 994 GB → 放模型 + L3 KV

结论：**12G 跑 35B-A3B 完全可行**，靠的不是把权重塞进显存，而是「热专家钉在显存 + 冷专家溢出到 96G 锁页内存 + PLE/embedding 全放内存」。

---

## 三、急速运行方案

### 1. 装引擎（手动，不用 install.ps1）
下载 `seppia-sm86-v0.8.2-r1-win64-sm86.zip` 解压到 `E:\seppia`，校验 `seppia.exe` SHA256（release 页给了：`986997F4...`），然后：
```bat
E:\seppia\bin\seppia.exe doctor
```

### 2. 下模型（HF 直连不通就加 `HF_ENDPOINT=https://hf-mirror.com`）
- 主模型：`unsloth/Qwen4-35B-A3B-GGUF` 的 **UD-IQ4_XS**（两个分片，启动时传第 1 个）
- **PLE n-gram 表**：同仓库的独立 GGUF（Q4 约 10.7 GiB），用 `--ple-path` 指定
- 草稿：`RadixArk/Qwen4-35B-A3B-Dflash2`（~754 MB 目录）或 Qwen4 的 `DFlash2-Q4_K_M.gguf`（更小，fork 已验证）
- 不要 mmproj（走 `--no-vision`）

### 3. 先干跑内存规划
```bat
E:\seppia\bin\seppia.exe plan <主模型.gguf> --vram-budget 10.5gb --ctx 32768 --quant kv=seal2 --embed-host on
```

### 4. 启动命令（核心）
```bat
set SEPPIA_PRUNED_UNEMBED=0
E:\seppia\bin\seppia.exe serve E:\models\Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf ^
  --vram-budget 10.5gb --vram-reserve 512mb ^
  --moe-host-budget auto --spill-mode auto --lm-head-q6 on ^
  --quant kv=seal2,draft=int4 ^
  --ctx 32768 --prefill-chunk 2048 --embed-host on --no-vision ^
  --ple-path E:\models\PLE-Q4.gguf --ple-io ram ^
  --drafter dflash2 --drafter-path E:\models\Qwen4-35B-A3B-DFlash2-Q4_K_M.gguf --draft-tokens 7 ^
  --default-effort low --port 8100
```

每个旋钮的作用：
- `--vram-budget 10.5gb`：硬上限，把被桌面占的 1.5G 让出来，防止 OOM
- `--moe-host-budget auto` + `--spill-mode auto`：装不下的专家放锁页主机内存（96G 随便放），CPU 能就地算就走 hybrid
- `--lm-head-q6 on`：把 lm_head 压到 Q6_K，省出的显存换成专家槽位
- `kv=seal2`（2.41 bit/val）：12G 卡省显存首选，上游 12G 数据就是用它
- `--ple-io ram`：PLE 表整块放内存，**别用 `direct`**（那是 SSD 流式，96G 内存没必要）
- `--embed-host on`：embedding 表放主机内存
- `--ctx 32768`：**不要用 `auto`**（会试图吃到 512K，12G 必炸）
- `--no-vision`：省掉视觉塔

### 5. 调优顺序（按收益排）
1. **先 `--drafter none` 跑 `seppia bench` 拿基线**，再开 DFlash2 对比——12G 上草稿也吃显存，可能得不偿失
2. **换更小量化**（UD-IQ3_XXS / UD-IQ2_XS）：专家体积小 → 12G 能常驻更多热专家 → 命中率↑。但 fork 的低比特内核是在 Qwen3.8 上验证的，Qwen4 MoE 路径**先 `seppia validate` 验完再上车**
3. ctx 从 32K 逐步加到 64K / 131K，盯显存峰值
4. 開 L3 KV：`--kv-disk E:\seppia-kv --kv-disk-budget 32G`，配合 `seppia warmup --preset opencode` 给 agent 场景做热启动
5. 系统卡顿时用 `SEPPIA_HOST_PIN_LIMIT_MB` 限制锁页内存

### 预期速度
3080Ti 的带宽/SM 略低于 3090，再扣掉 1.5G 桌面占用，**保守预期 decode 在 100–200 tok/s 区间**（fork 在 20G 卡上无草稿 ~140、DFlash2 ~173–190；上游 12G 的 280.9 是另一套短文本 benchmark，不能直接横向比）。实际以 `seppia bench` 为准。

---

## 四、风险与取舍
- **BUSL-1.1**：商用有营收门槛，先读 LICENSE
- **fork 是上游 v0.8.2 快照 + 低比特补丁**，QSA indexer 未接入；如果只跑 Qwen4，也可以考虑上游的 sm_86 预编译（有 cu134/cu128 双版本、`install.ps1` 可用），上游 main 的长上下文注意力更完整
- **单槽单请求**，不支持并发批量
- Windows WDDM 锁页比 Linux 严，你 96G 完全不是问题

需要我直接动手吗？我可以帮你下载安装、跑 `doctor` / `plan` 干跑、再用 `bench` 出一组基线数据（`E:\Qwen4-35B-A3B-1` 目前是空目录，我不会往里写东西除非你同意）。

Sources
- [snenging/seppia-sm86](https://github.com/snenging/seppia-sm86)
- [sfumato-ai/seppia](https://github.com/sfumato-ai/seppia)
- [seppia：单卡24 GiB跑Qwen4-35B-A3B与1M上下文的C++20/CUDA推理引擎](https://nuowa.net/2903)
- [N卡极致性能：seppia与strata跑Qwen4-35B-A3B实测对比](https://m.163.com/dy/article/LEI721RH055616Z4.html)
- [50系显卡qwen4-35b：basalt、seppia、strata对比](https://zhuanlan.zhihu.com/p/2114305722108453038)
- [实测 Qwen4-35B-A3B 显存账：为什么传统部署劝退 8G 卡](https://juejin.cn/post/7719818138443071528)
- [10496 个 MoE 专家怎么放？Qwen4-35B-A3B 专家卸载与 expert-profile 调优指南](https://m.blog.csdn.net/gitblog_06812/article/details/162472707)
- [Qwen4-35B-A3B 预填充 11127 t/s 复现指南（RTX 4080 16G）](https://m.bilibili.com/opus/1281208492719341574)





---



确认执行落地，支持自动识别模型+手动输入模型全路径。
最终交付一份脚本和脚本说明即可（格式参考E:\Qwen4-35B-A3B\strata-start-qwen4_V2.12.cmd + E:\Qwen4-35B-A3B\strata-start-qwen4_V2.12.md）



继续测试：把 7 个 PowerShell 片段逐一放进真实 `for /f` 行里跑端到端单测。

`RESOLVE` 的 ERR 分支和分片纠正都正常了，但 `SCAN` 无输出、目录 Pick 也没找到模型。把错误信息显示出来查这两处（还有 PS_NV 里多出的 `>`）。

直接在 Python 里跑 PS 都正常，问题出在 `for /f` 里转义后的版本。把 `2>nul` 去掉看 PS 在 `for /f` 里实际收到的报错。

原因确定：在 `for /f` 的**反引号字符串**里，`^` 不会被吃掉，原样传给了 PowerShell 导致 `^|` 语法错误。反引号内本来就可以直接写未转义的 `|`。验证一下不转义 `|` 的版本。

全部通过了：不转义 `|`、把 PS 代码放进 `B_xxx` 变量用 `!B_xxx!` 引用即可彻底绕开 `for /f` 的解析坑。把模板里所有 EncodedCommand 调用改成 `usebackq` + `-Command "!B_xxx!"`（分号分隔），重新生成并测试。

内联 Python 字符串的 `\U` 转义导致脚本没执行（跑的还是旧生成器）。用原始字符串重跑。

路径统一用正斜杠避开转义问题，重跑生成与检查。

`EncodedCommand` 只剩文件头注释里的一处字样，把注释也更新掉再跑。

重新通过检查。现在跑完整测试套件（自动 Quick、手动全路径/第 2 分片/特殊字符路径/目录/错误重输取消、逐级菜单）。

Bash 工具会吞反斜杠，改用 Write 工具写测试脚本文件再执行，避免转义干扰。

GPU 查询变量没拿到值，直接看下生成脚本里 CHECK_GPU 那段实际长什么样并手动跑一下。

`B_NV` 还是旧的 Base64 值，说明模板里存的是旧字符串而不是占位符。查一下模板里的实际占位行和 build.py 的替换逻辑。

模板已是新占位符，只是 `build.py` 还是旧的（前面那次因断言中断没写成）。用 Write 直接写好新的生成器并执行。

Write 因并发校验被拒且 Bash 并行跑了旧文件。改成串行执行。

T0/T1/T2 全部通过（GPU、引擎、自动/手动路径都对）。T3 返回 0 是因为测试管道喂 `\r\n` 时 cmd 的 `set /p` 多弹出了一个空回车（空回车按设计选了候选 1）。验证用 `\n` 换行作为自动化输入。

改用 Edit 工具直接改测试文件（不经过 shell 转义层）。

直接用 Write 覆盖测试文件（已读过，避免裸 CR 字符问题）。

这是 Windows 管道喂 `set /p` 的经典行为差异（和真实键盘控制台输入不同）。我写个最小实验确认 `set /p` 对 `\n` 和 `\r\n` 的精确消费方式，以便自动化测试喂对输入。

`set /p` 对管道输入会一次性预读丢弃后续内容（管道特性），改成**输入重定向自文件**（可 seek 的文件句柄）就能逐行正确读取。验证一下。

直接给子进程传 `stdin=open(文件,'rb')` 文件句柄（不经 cmd 的 `<` 解析）。

文件句柄重定向完美逐行读取。更新测试套件用它跑全部 8 组场景。

直接用 Write 重写完整测试文件（不经过 shell 替换），再运行。

又是并行调用导致 Write 未生效。串行做：先读再写，单独一步再跑。

旧测试文件已删除，写入全新测试文件。

T0–T4 全过了。T5 抓到一个真正的批处理 bug：主流程里 `if defined EXPLICIT_MODEL ( ... call ... if not "%NORM_OK%"=="1" ... )` 在括号块内用了 `%NORM_OK%`，它在整个括号块解析时就被提前展开成调用前的值，导致成功调用也进了错误分支。改成延迟展开 `!NORM_OK!` 并排查全脚本同类写法。

T0–T6 全部通过。T7 失败只是测试自建硬链接跨盘（C→D）不允许，改用本地小占位文件测分片缺失检测即可。

8 组逻辑测试全部通过。现在做最重要的**端到端真实启动测试**：用脚本实际拉起 `seppia serve`（测试端口 8125，不自动开浏览器），验证就绪检测、API 对话，然后按 PID 精准停掉测试服务。

测试又抓到一个典型 cmd 规则：批处理的 `%~1` 参数默认把 `=` 当分隔符，所以 `/Port=8125` 被拆成了 `/Port` 和 `8125` 两个参数。把命名参数统一改成空格分隔的 `/Model <路径>`、`/Port <端口>`（位置参数传模型路径也完全支持），更新帮助并同步测试。

用 Edit 工具直接改模板文件（彻底不碰 shell 转义）。先读相关片段。

回归 T0–T6 全过（T7 是测试脚本里跨盘硬链接的旧写法，前面已单独验证过逻辑）。现在跑端到端真实 `serve` 测试。

又是同类括号展开坑：`shift /1` 放在 `( ... )` 块内时，`%~1` 在块解析时就固定成了 `/Port` 本身。把参数解析改为扁平标签结构（不用括号包住 `shift`），彻底避开。



---



[@windows-cmd-scripting](skill://windows-cmd-scripting) 使用这个技能创建相关的cmd脚本。和【E:\Qwen4-35B-A3B\strata-start-qwen4_V2.12.cmd】类似提供相同的模板供选择。



我先读取 Strata 参考脚本里的模板菜单结构，以及当前脚本模板的现状，按技能规范重做模板选择与参数解析。

我查看 Strata 脚本中 `MENU_QUICKSTART` / `MENU_PROFILE` 的模板选项原文，以及当前模板后半部分的菜单实现。

模板的参数解析已经是扁平结构。接下来我核对技能自带模板与构建脚本，按技能规范补齐端口探测和菜单校验。

现在按技能规范做三处增强：端口占用探测改用 `Get-NetTCPConnection`（失败回退 `netstat`）、参数档位菜单支持循环重输、模型路径输入在延迟扩展关闭下读取（保留路径中的 `!`）。

`:READ_MM_IN` 子程序那处匹配不唯一，我补上上下文后重新插入，再构建并跑技能静态检查。

静态检查通过（GBK、无 BOM、0 错误 0 警告）。现在修正测试脚本里跨盘硬链接的写法，跑逻辑回归和 `/Port 8125` 真实启动测试。

找到原因：`endlocal & set "MM_IN=%MM_IN%"` 在路径同时含引号和 `&` 时引号提前闭合。改用双层 `setlocal` + `for` 变量回传，这种写法对 `&`、`!`、引号、括号都不会被二次解析。

现在重新构建、静态检查，并跑逻辑回归与真实启动测试。

参数解析和全部 T0–T8 测试都通过了。现在报 8125 端口占用，我查一下是不是之前残留的测试进程。

Bash 把 PowerShell 的 `$_` 当成了 shell 变量，我改用 Python 调 PowerShell 查询。

8125 端口上是今天凌晨 01:03 我上次测试遗留的 `seppia.exe`（PID 18892）。我清理掉这个测试残留进程及其服务窗口，再重跑真实启动测试。

命令转入后台运行，我看一次输出文件了解当前进度。

测试在后台继续。趁这段时间我读取 Strata 参考说明文档的结构，撰写配套的 `.md` 说明。

参考文档结构清楚了。我顺便查一下之前实测留存的速度记录和脚本关键行号，保证说明文档里的数据与行号准确。

报告是调研阶段的。我从本次会话记录里核对落地阶段实测的 bench/plan 原始数字。

实测数字已核对到原始日志。我顺便查一下后台 `test_serve.py` 当前服务在 8125 上的响应状态。

8125 端口服务已正常响应模型列表（`qwen4-35b-a3b`），说明启动链路已通。我再核对基线 bench 的精确命令参数和复测中位数，然后写说明文档。

后台测试仍在收尾，我先写配套的说明文档 `seppia-start-qwen4_V1.md`（UTF-8，结构对齐 Strata 参考文档），验证段落待后台结果返回后再最终确认。

说明文档初稿已写好。现在查看后台 `test_serve.py` 的输出与服务进程状态。

`seppia.exe` 已经不在运行，但 Python 管道缓冲还没落盘。我查一下 `test_serve.py` 进程本身是否已结束。

`test_serve.py` 已跑 11 分钟且 `seppia.exe` 已退出，疑似测试脚本用 `capture_output` 管道被子窗口句柄拖住（或已超时）。我检查 8125 端口与服务窗口残留状态并清理测试进程。

原因确认：测试脚本用 `capture_output=True` 捕获启动器输出，而独立服务窗口继承了管道写句柄，导致启动器退出后 Python 仍在等管道 EOF。这只是测试脚本的问题（双击运行不存在管道读取方）。我清理本次测试进程并改成输出重定向到日志文件后重跑。

现在运行修正后的端到端测试脚本（预计 1–2 分钟完成启动、推理与清理）。

端到端真实测试通过：启动到就绪 35 秒，`/v1/chat/completions` 精确回复“在跑”（耗时 1.04 秒），测试服务已清理干净。现在把生成目录里的启动文件恢复为默认 8100 端口，并检查交付目录无测试残留。

Git Bash 把 `/DryRun`、`/Quick` 参数自动转成了盘符路径，DryRun 没生效。改用 Python 调用重新生成默认启动文件。

启动文件已恢复为默认端口 8100。最后更新说明文档里的 `SEPP_PORT` 优先级表述与端到端实测结果。

已完成交付，两份文件都在 `E:\Qwen4-35B-A3B-1\`：

- 启动脚本：[seppia-start-qwen4_V1.cmd](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.cmd)
- 脚本说明：[seppia-start-qwen4_V1.md](file:///E:/Qwen4-35B-A3B-1/seppia-start-qwen4_V1.md)

**本次按你的要求落地的要点**

1. **按 `windows-cmd-scripting` 技能规范交付**：GBK（代码页 936）、CRLF、无 BOM；中文提示/报错/帮助；`[信息]/[错误]/[提示]` 标签、`1/5`–`5/5` 阶段分隔、`:END` 统一退出码（0/10/20/30/50/80）；通过技能自带 `Test-CmdScript.ps1` 静态检查（0 错误 0 警告）及 `/?` 执行检查。端口占用探测改为 `Get-NetTCPConnection`，失败时回退 `netstat` 精确匹配。
2. **与 Strata 脚本一致的模板选择体验**：参数档位（`1 turbo` / `2 balance` / `3 long`，支持循环重输）→ 快速启动确认（回车直接启动，`n` 进入 8 个逐级微调菜单）→ 在 `seppia-run\` 生成可独立双击复用的 `seppia-qwen4-launch.bat`。
3. **自动识别模型 + 手动输入模型全路径**：支持交互粘贴/拖入（含引号、空格、`&`、`!` 的路径均可正确处理）、位置参数、`/Model <路径>`、`SEPP_MODEL`、文件夹路径；传第 2 分片会自动纠正为第 1 分片，自动校验分片完整性与 `.crdownload` 未下载完文件。
4. **参数写法注意**：`cmd` 会把 `=` 拆参，命名参数统一用空格：`/Port 8125`、`/Model "路径"`。

**验证结果**

- 逻辑回归 T0–T8 全部通过（自动 Quick 选模型/引擎、第 2 分片纠正、`&` 路径、错误路径取消、文件夹输入、全菜单遍历、非法环境变量拒绝、缺分片检测、不存在路径返回 20）。
- 真实端到端 `serve` 测试通过：`/Quick /Port 8125` 从调起到就绪 35.0 秒，`/v1/chat/completions` 在 1.04 秒内精确回复“在跑”。测试服务和窗口已清理，`seppia-run\` 启动文件已恢复默认端口 `8100`。
- 默认 `turbo` 档对齐本机实测最快配置（`kv=seal2` + 16K 上下文 + 原生 MTP `k=7`），此前实测 decode 达 **chat 147.7 / code 182.5 tok/s**，PLE 直接读模型第 2 分片，无需额外下载。

---





给出1份128K上下文+256K上下文的运行和测试报告。发现问题则就地修复，尽可能调优确保运行稳定+decode速度稳定。



---



我先做 `plan` 规划和参数摸底（128K/256K 在不同 KV 精度与 `--kv-grow` 下的显存/锁页内存分配、专家槽数），再实际启动服务灌入真实长上下文压测 decode 速度与稳定性。发现问题会就地改脚本并同步说明文档，最后交付一份测试报告。

`plan` 结果很有价值：12G 显存下 256K 用 `seal2`/`seal3` 可行（弹性 KV 初始只占十几 MiB），而 `int8` KV 在 256K 直接 INFEASIBLE（需 2928 MiB 超出弹性回收上限 1934 MiB）。我再确认其余参数说明与当前内存余量，然后设计真实长上下文压测。

`plan` 显示 128K 下 `int8`/`seal4`/`seal2` 均可行，256K 下 `seal2`/`seal3`/`seal42` 可行（`int8` 不可行）。我再查看隐藏的高级参数里有没有与长上下文注意力、KV 增长或前缀缓存相关的开关。

我快速扫一下二进制里支持的环境变量与监控接口名，便于压测时采集显存、KV 页数和专家命中率指标。

二进制里确认有 `/metrics`、`/v1/stats` 监控接口，以及 `SEPPIA_MTP_ADAPT_*` 等自适应投机参数。我先在 128K 配置下启动一台测试服务，摸清监控指标结构、流式 usage 返回和预填吞吐，用来估算 256K 压测耗时。

运行 128K 摸底测试（含一次约 16K–20K token 流式请求和指标采集）。

监控接口和流式 usage 都可用，实测 16K 新鲜提示预填约 1752 tok/s，服务 22.7 秒就绪。下面我搭一套带“埋针召回（检验长上下文准确性）+ 前缀缓存复用统计 + 流式逐段耗时 + 服务端 `/v1/stats` 与引擎 `[seppia:perf]` 日志”的压测框架，先把 128K 基线完整跑一遍。

压测库已就绪。我先确认引擎是否支持 `min_tokens` / `ignore_eos`（保证每次测试精确生成 256 个 token，便于公平比较 decode 速度和方差）以及多轮前缀缓存是否命中。

`min_tokens` 和 `tokenize` 都支持。我给 `chat()` 加上引擎日志字段（`accept` 接受率、`reuse` 复用模式、`decode_s`/`prefill_s`）的结构化解析，并编写多轮渐进填充压测驱动。

我把埋针选择逻辑简化为按已发送字符区间精确筛选（保证被问到的埋针一定已在上下文中，并轮流覆盖前/中/后段位置）。

埋针问答请求不强制最小输出长度（让模型自然作答以真实检验召回），decode 测试才固定 256 token。现在运行 128K 基线（当前 `long` 档参数：seal2、ctx 131072、MTP k7、prefill 1024）。

语料返回语句的元组解包写错了（`NEEDLES` 本身就是三元组列表），修正后重跑。

128K 基线暴露出一个**关键问题**：服务没崩、埋针口令召回正确、单次 decode 115.7–154.3 tok/s，但**多轮对话大量出现 `reuse=none`（整段 12 万 token 全量重预填，每次耗时 80 秒）**！只有紧跟上一轮用户消息末尾的那次请求命中了 `reuse=extend`（复用 121,927 token，预填仅 0.26 秒）。我马上查日志和复现规律，定位为什么多轮历史没有命中前缀缓存。

日志揭示了明确规律：凡是 `reuse=none` 的请求都伴随 `kv-shrink -> 128 pages`（整段 KV 被丢弃重算），而唯一一次命中 `reuse=extend` 的请求前一轮恰好只生成了 19 个 token、几乎没有推理段。怀疑是 **MTP/思考段（`<think>` 推理 token）重新渲染进历史时 token 不一致**导致增量会话扩展失败。我马上做一组对照实验验证（含回传 `reasoning_content`、关闭思考 `effort=none` 对比）。

测试转入后台运行（`python -u` 无缓冲），我读取当前输出看已完成的用例结果。

趁后台对照测试运行，我从二进制字符串里查一下 `reuse` 模式的枚举值，理解引擎支持哪几种 KV 复用路径。

引擎内部复用 Qwen3.8 的前缀缓存模块（日志字符串 `qwen38: prefix cache hit src=`、`min_prefix_align_tokens`）。我进一步搜索前缀缓存对齐与开关相关的字符串和调试日志线索。

发现关键调试开关：`QWEN38_PREFIX_DEBUG` 会输出每次请求的缓存命中/失配原因，`QWEN38_PREFIX_RAM_MB` 控制 RAM 快照大小。先读取刚才的三组多轮复用对照结果。

后台输出还没落出第一组结果，我直接看测试进程与各用例服务日志的实时进度，排查是否卡在某次请求。

刚才机器在 01:46–07:40 之间休眠过一次（日志出现 `prefill_s=21276s`、系统时间从 01:46 跳到 07:40），休眠期间计时器跳变导致耗时统计失真，醒来后 GPU/CUDA 上下文正常恢复。后续测试我改用活跃时段数据并剔除跨休眠样本。现在读取已恢复运行的对照测试输出。

我等待后台测试写出三组结果（最多等 110 秒，结果齐了就立即返回）。



---







引擎正在运行，检查一下引擎的输出，我发现它并没有我使用strata下prefill+decode速度快，是不是可以再次优化，例如将并发设置为1



---







DFlash2 权重下载已完成。我先核对下载日志和文件大小（不触碰 GPU，等 A/B 压测跑完再测 DFlash2）。

权重主体 `model.safetensors`（790,326,352 字节，与官方大小完全一致）已就位，但 `config.json` 没下下来。我查看原因并补齐配置文件。

`config.json`（2072 B）也已通过镜像补齐。趁 GPU 压测还在跑，我用纯 CPU 的 `seppia plan` 干跑验证 DFlash2、`hybrid`、`suffix`、`auto` 草稿器以及更大 `prefill-chunk`（4096/8192）的显存规划与专家槽影响（不占用 GPU）。

`seppia plan`（纯 CPU 干跑）已经揭示了几个很有价值的信息：

- **DFlash2 草稿器在 12G 显存下非常划算**：5 层滑窗小模型只占很少显存，且自带量化后专家缓存槽从纯 MTP 的约 3522 个提升到 **4057–4104 个**（约 +15% 专家缓存容量，意味着更高的专家命中率）。参数细节：`--drafter dflash2` 不传 `--draft-tokens` 时默认窗口很小（`T<=3`）；传 `--draft-tokens 7` 时启用 **Tree-DFlash2（`T<=8`）**，正好对应 `block_size=8`。
- **`hybrid` 草稿器实际是 `Adaptive MTP-1 + Suffix`**（自适应 MTP + 后缀匹配），比单纯 MTP 多了后缀草稿加成。
- `prefill-chunk 8192` 也可行（scratch 增至约 755 MiB，专家槽仍有约 3800 个）。

DFlash2 权重（`model.safetensors` + `config.json`）已在 `E:\seppia\dflash2-qwen4\` 准备就绪，等当前 6 组基线 A/B 跑完后，我立即把 `DFlash2 (T<=7)`、`Tree-DFlash2 (k=7)` 和 `DFlash2 + suffix` 组合加入实测对比，并一并测 `prefill-chunk` 4096/8192 对冷启动 prefill 速度的提升。



---







### 你刚刚说到的【 DFlash2 (T<=7)、Tree-DFlash2 (k=7) 和 DFlash2 + suffix 组合】这3种组合指的是什么？



我先用几个纯 CPU 的 `seppia plan` 干跑把这几种模式的准确内部名称和窗口参数核实清楚（不占 GPU），避免凭字面猜测解释。

`--drafter hybrid` 在传入 DFlash2 权重目录时确实会组合成 `DFlash2 + Suffix`。我再补查一下这个组合在不同 `k` 下的窗口大小。

这三种都是 Seppia **投机解码（drafter）的参数组合**。先用一句话解释背景：投机解码就是让一个“便宜的小模型/匹配器”先快速猜出后面几个 token，35B 主模型一次前向批量验证，猜对几个就一次吐出几个。`T`（verify window）指**主模型每轮一次验证的最大 token 位置数**，`T<=8` 即理论上单轮最多产出 8 个 token；括号里的 `(int4)` 指草稿权重加载时按 int4 量化。

下面三个名字和对应窗口值，都是我刚用 `seppia plan` 在纯 CPU 干跑里核实出的引擎原文（`spec:` 字段）：

| 组合名称               | 实际启动参数                                                 | `plan` 输出原文                          | 含义                                                         |
| ---------------------- | ------------------------------------------------------------ | ---------------------------------------- | ------------------------------------------------------------ |
| **DFlash2 (T<=7)**     | `--drafter dflash2 --drafter-path E:\seppia\dflash2-qwen4 --draft-tokens 6` | `DFlash2 (int4 \| T<=7 user)`            | 独立的 5 层小草稿模型（约 395M 参数，不是主模型自带的 MTP 头），从主模型中间层抽取特征后**一次性并行**提出 6 个候选 token，加 1 个主模型自采样位置，共 7 个验证位置。注意：不传 `--draft-tokens` 时默认只有 `T<=3`，窗口偏小 |
| **Tree-DFlash2 (k=7)** | `--drafter dflash2 --drafter-path E:\seppia\dflash2-qwen4 --draft-tokens 7` | `Tree-DFlash2 (int4 \| T<=8 user)`       | 同样用 DFlash2 权重，但 `k=7` 时窗口拉满到它的原生块大小 `block_size=8`（`T<=8`），且验证方式从**单链候选**升级为**树状分支候选**：除了最可能的一条路径，还带分支备选一起验证——主干猜错时分支仍可能接住，提高每轮接受长度，代价是每轮验证计算量略增 |
| **DFlash2 + Suffix**   | `--drafter hybrid --drafter-path E:\seppia\dflash2-qwen4`（同样可加 `--draft-tokens`，`k=7` 时也是 `Tree-DFlash2 ... + Suffix`） | `DFlash2 (int4 \| T<=6/7 user) + Suffix` | **双草稿器混合**：`--drafter hybrid` 的含义是“神经草稿器 + 后缀草稿器”。指定 DFlash2 路径后神经部分用 DFlash2；`+ Suffix` 是一个**不跑神经网络的 n-gram 匹配器**，直接在你刚给的上下文和已生成代码里找重复片段猜后续 token |

**为什么想测这三种**（对应你体感的 prefill/decode 不如 Strata）：

1. **和 Strata 同源思路**：Strata 在你机器上跑出 159 tok/s 的默认组合就是 `DFlash2 spec 6 + suffix drafter 3`（验证窗口 8、draft conf 0.50）。前面两种是 Seppia 里 DFlash2 的“纯线性窗口 7”和“树状窗口 8”版本；第三种 `DFlash2 + Suffix` 则是 Strata 那套“DFlash2 猜新内容 + Suffix 抄上下文重复片段”组合在 Seppia 里的直接对应实现。
2. **比当前纯 MTP 更适合写代码/agent**：Suffix 几乎零额外算力就能高命中工具调用、代码改写里的重复片段；DFlash2 并行起草也比主模型自带的 MTP 头串行猜 token 省开销，而且 DFlash2 只占 5 层小模型，给主模型留出的专家缓存槽反而更多（规划里约 4057–4104 槽 vs 纯 MTP 约 3522 槽），专家命中率更高、decode 更不容易掉速。

不过规划数字不等于实测速度——树状验证的额外开销和 Suffix 的实际收益都得在这张 3080 Ti 上跑出来才算数。当前后台第一批 6 组基线 A/B 还在跑，跑完我就把这三套一起上机对比，用同一套测试负载给出真实 prefill/decode 数据再选定默认项。





---









