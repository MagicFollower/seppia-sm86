@echo off
chcp 936 >nul <nul
REM =====================================================================
REM  seppia-start-qwen4_V1.cmd  v1.0
REM  Start Qwen4-35B-A3B on Seppia (snenging/seppia-sm86, sm_86 build).
REM  Target: RTX 3080 Ti 12 GB VRAM + 96 GB RAM (expert LRU + host spill).
REM  Save as GBK (code page 936), CRLF, WITHOUT BOM.
REM
REM  Usage:
REM      seppia-start-qwen4_V1.cmd                          interactive
REM      seppia-start-qwen4_V1.cmd "D:\path\model.gguf"     model path given
REM      seppia-start-qwen4_V1.cmd "D:\path\to\model-dir"   model folder given
REM      seppia-start-qwen4_V1.cmd /Model "D:\...\x.gguf"    named model arg
REM      seppia-start-qwen4_V1.cmd /Port 8125                 set service port
REM      seppia-start-qwen4_V1.cmd /Quick                    defaults, no menu
REM      seppia-start-qwen4_V1.cmd /DryRun                   only write files
REM      seppia-start-qwen4_V1.cmd /?                        help
REM
REM  Exit codes:
REM      0 = success   10 = cancelled   20 = invalid input
REM      30 = missing capability (engine / GPU)   50 = readiness timeout
REM      80 = operation failed
REM
REM  Neither seppia.exe nor model weights are downloaded by this script.
REM  Model path (full .gguf path or folder), PLE path and DFlash2 path can
REM  be typed in at prompts, dragged in, or passed through SEPP_* vars.
REM  PowerShell helper snippets are embedded inline via -Command (pure ASCII,
REM  no double quotes or pipes issues, so spaces and "&" in paths work).
REM =====================================================================
setlocal EnableExtensions DisableDelayedExpansion
title Seppia Qwen4-35B-A3B 启动器 V1
set "EC=0"
set "NO_PAUSE="
set "QUIET="
set "DRY_RUN="
set "ARG_QUICK="
set "ARG_MODEL="
set "ARG_PORT="
set "ARG_DRAFTER="
set "TOOL=%~nx0"
set "SCRIPTDIR=%~dp0"
if "%SCRIPTDIR:~-1%"=="\" set "SCRIPTDIR=%SCRIPTDIR:~0,-1%"
pushd "%SCRIPTDIR%" >nul 2>&1
set "PS_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS_EXE%" set "PS_EXE=powershell"
set "SEPPIA_ZIP_URL=https://github.com/snenging/seppia-sm86/releases/download/sm86-v0.8.2-r1/seppia-sm86-v0.8.2-r1-win64-sm86.zip"
set "SEPPIA_SUMS_URL=https://github.com/snenging/seppia-sm86/releases/download/sm86-v0.8.2-r1/SHA256SUMS.txt"
set "SEPPIA_ZIP_SHA=873c5a1be8acc865e13a0837648e79b970c7774339de42cf391ff899a926a42a"

set "B_RESOLVE=$ErrorActionPreference='SilentlyContinue';$p=$env:MODEL_IN.Trim().Trim([char]34);$pri=@('IQ4_XS','IQ4_NL','IQ3_XXS','Q4_K_M','Q4_K_XL','Q5_K_M');function Rk($n){$i=0;foreach($k in $pri){if($n.IndexOf($k,[StringComparison]::OrdinalIgnoreCase) -ge 0){return $i};$i++};return 99};function Pick($dir){$c=Get-ChildItem -LiteralPath $dir -Filter *.gguf -File | Where-Object {$n=$_.Name; ($n -match '(?i)qwen4') -and ($n -notmatch '(?i)mmproj|dflash|draft|ngram|ple|per_layer') -and (($n -notmatch '-000\d\d-of-') -or ($n -match '-00001-of-')) -and ($_.Length -gt 1GB)} | Sort-Object @{Expression={Rk $_.Name}},Name | Select-Object -First 1;if($c){return $c.FullName}else{return ''}};if(Test-Path -LiteralPath $p -PathType Container){$f=Pick $p;if(-not $f){foreach($s in (Get-ChildItem -LiteralPath $p -Directory | Select-Object -First 40)){$f=Pick $s.FullName;if($f){break}}};if(-not $f){'ERR;DIR_NOMODEL';exit 0};$p=$f}else{if(-not (Test-Path -LiteralPath $p)){'ERR;NOT_FOUND';exit 0};if([IO.Path]::GetExtension($p) -ne '.gguf'){'ERR;NOT_GGUF';exit 0}};if($p -match '-000\d\d-of-'){$s1=[regex]::Replace($p,'-000\d\d-of-','-00001-of-');if(-not (Test-Path -LiteralPath $s1)){'ERR;NO_SHARD1';exit 0};$p=$s1};'OK;'+$p"
set "B_SCAN=$ErrorActionPreference='SilentlyContinue';$dirs=@();foreach($d in ($env:MODEL_DIRS -split ';')){if($d -and (Test-Path -LiteralPath $d)){$dirs+=$d}};$pri=@('IQ4_XS','IQ4_NL','IQ3_XXS','Q4_K_M','Q4_K_XL','Q5_K_M');function Rk($n){$i=0;foreach($k in $pri){if($n.IndexOf($k,[StringComparison]::OrdinalIgnoreCase) -ge 0){return $i};$i++};return 99};$all=@();foreach($d in $dirs){foreach($f in (Get-ChildItem -LiteralPath $d -Filter *.gguf -File)){$n=$f.Name;if($n -notmatch '(?i)qwen4'){continue};if($n -match '(?i)mmproj|dflash|draft|ngram|ple|per_layer'){continue};if(($n -match '-000\d\d-of-') -and ($n -notmatch '-00001-of-')){continue};if($f.Length -lt 1GB){continue};$all+=$f}};$all=$all | Sort-Object FullName -Unique | Sort-Object @{Expression={Rk $_.Name}},FullName | Select-Object -First 12;foreach($f in $all){'{0};{1}' -f $f.FullName,[math]::Round($f.Length/1GB,1)}"
set "B_SHARDS=$ErrorActionPreference='SilentlyContinue';$m=$env:MODEL;$dir=Split-Path -LiteralPath $m -Parent;$tot=1;$miss=@();$s2='';if($m -match '-00001-of-(\d+)\.gguf$'){$tot=[int]$Matches[1];for($i=2;$i -le $tot;$i++){$s=[regex]::Replace($m,'-00001-of-',('-{0:d5}-of-' -f $i));if(Test-Path -LiteralPath $s){if($i -eq 2){$s2=$s}}else{$miss+=$s}}};'TOTAL;'+$tot;if($s2){'SHARD2;'+$s2};foreach($s in $miss){'MISS;'+$s};foreach($c in (Get-ChildItem -LiteralPath $dir -Filter *.crdownload -File)){'CR;'+$c.Name}"
set "B_PLE=$ErrorActionPreference='SilentlyContinue';$dir=$env:MODEL_DIR;$c=Get-ChildItem -LiteralPath $dir -Filter *.gguf -File | Where-Object {($_.Name -match '(?i)ple|ngram|per_layer') -and ($_.Name -notmatch '-000\d\d-of-') -and ($_.Length -gt 100MB)} | Select-Object -First 1;if($c){'EXT;'+$c.FullName}"
set "B_DF=$ErrorActionPreference='SilentlyContinue';function Valid($p){if(-not $p){return $false};if(Test-Path -LiteralPath $p -PathType Leaf){if([IO.Path]::GetExtension($p) -eq '.gguf'){return $true};return $false};if(Test-Path -LiteralPath $p -PathType Container){$st=Get-ChildItem -LiteralPath $p -Filter *.safetensors -File;if($st){return $true};$g=Get-ChildItem -LiteralPath $p -Filter *.gguf -File;if($g){return $true}};return $false};if($env:DF_IN){if(Valid $env:DF_IN){'OK;'+$env:DF_IN}else{'BAD;invalid'};exit 0};foreach($d in ($env:DF_DIRS -split ';')){if(-not $d){continue};if(-not (Test-Path -LiteralPath $d)){continue};if($d -match '(?i)dflash'){if(Valid $d){'OK;'+$d;exit 0}};$files=Get-ChildItem -LiteralPath $d -Filter *.gguf -File | Where-Object {$_.Name -match '(?i)dflash'} | Sort-Object @{Expression={if($_.Name -match 'Q4_K_M'){0}else{1}}},Name;foreach($f in $files){'OK;'+$f.FullName;exit 0};foreach($sd in (Get-ChildItem -LiteralPath $d -Directory | Where-Object {$_.Name -match '(?i)dflash'})){if(Valid $sd.FullName){'OK;'+$sd.FullName;exit 0}}}"
set "B_NV=& nvidia-smi '--query-gpu=name,memory.total,memory.free' '--format=csv,noheader,nounits' | Select-Object -First 1 | ForEach-Object { $p=$_ -split ','; if($p.Count -ge 3){ $p[0].Trim() + ';' + $p[1].Trim() + ';' + $p[2].Trim() } }"
set "B_ENG=$ErrorActionPreference='SilentlyContinue';$sd=$env:SEPP_SCRIPTDIR;$cand=@();if($env:SEPP_EXE -and (Test-Path -LiteralPath $env:SEPP_EXE -PathType Leaf)){$cand+=$env:SEPP_EXE};$pat=@(($sd+'\seppia\bin\seppia.exe'),($sd+'\bin\seppia.exe'),($sd+'\seppia.exe'),($env:LOCALAPPDATA+'\seppia\bin\seppia.exe'),'E:\seppia\bin\seppia.exe','E:\seppia\*\bin\seppia.exe','D:\seppia\bin\seppia.exe','D:\seppia\*\bin\seppia.exe');foreach($p in $pat){foreach($m in (Get-Item -Path $p -ErrorAction SilentlyContinue)){if($m -is [IO.FileInfo]){$cand+=$m.FullName}}};$gc=Get-Command seppia.exe -ErrorAction SilentlyContinue;if($gc -and $gc.Source){$cand+=$gc.Source};foreach($c in ($cand | Select-Object -Unique)){$v=& $c '--version' 2>$null;if($LASTEXITCODE -eq 0 -and $v){$c+';'+($v | Select-Object -First 1);break}}"
set "B_PORT=$ErrorActionPreference='SilentlyContinue';$p=[int]$env:CHECKP;try{$c=@(Get-NetTCPConnection -LocalPort $p -State Listen -ErrorAction Stop);$b=0;if($c.Count -gt 0){$b=1};'BUSY;'+$b;exit 0}catch{'FALLBACK;0';exit 0}"

rem ---- argument parsing (delayed expansion stays off here) ----
:PARSE
if "%~1"=="" goto PARSE_DONE
set "ARGMODE=1"
set "ITEM=%~1"
if /i "%ITEM%"=="/?" goto SHOW_HELP
if /i "%ITEM%"=="-?" goto SHOW_HELP
if /i "%ITEM%"=="/help" goto SHOW_HELP
if /i "%ITEM%"=="/NoPause" (set "NO_PAUSE=1" & goto PARSE_NEXT)
if /i "%ITEM%"=="/Quiet" (set "QUIET=1" & set "NO_PAUSE=1" & goto PARSE_NEXT)
if /i "%ITEM%"=="/Quick" (set "ARG_QUICK=1" & set "NO_PAUSE=1" & goto PARSE_NEXT)
if /i "%ITEM%"=="/DryRun" (set "DRY_RUN=1" & set "NO_PAUSE=1" & goto PARSE_NEXT)
if /i not "%ITEM%"=="/model" goto PARSE_NOT_MODEL
shift /1
set "ARG_MODEL=%~1"
if not defined ARG_MODEL goto PARSE_NEED_VALUE
goto PARSE_NEXT
:PARSE_NOT_MODEL
if /i not "%ITEM%"=="/port" goto PARSE_NOT_PORT
shift /1
set "ARG_PORT=%~1"
if not defined ARG_PORT goto PARSE_NEED_VALUE
goto PARSE_NEXT
:PARSE_NOT_PORT
if /i not "%ITEM%"=="/drafter" goto PARSE_NOT_DRAFTER
shift /1
set "ARG_DRAFTER=%~1"
if not defined ARG_DRAFTER goto PARSE_NEED_VALUE
goto PARSE_NEXT
:PARSE_NOT_DRAFTER
if "%ITEM:~0,1%"=="/" (
    echo [错误] 不认识的参数 %ITEM%。输入 /? 查看用法。
    set "EC=20"
    goto END
)
if defined ARG_MODEL (
    echo [错误] 只接受一个模型路径参数。输入 /? 查看用法。
    set "EC=20"
    goto END
)
set "ARG_MODEL=%ITEM%"
:PARSE_NEXT
shift /1
goto PARSE

:PARSE_NEED_VALUE
echo [错误] /Model、/Port 或 /Drafter 后面缺少值。
set "EC=20"
goto END

:SHOW_HELP
call :HELP
set "EC=0"
goto END

:PARSE_DONE
setlocal EnableDelayedExpansion
call :BANNER

call :STAGE "1/5 环境与引擎检查（GPU、显存、内存、seppia.exe）"
call :CHECK_GPU
if not "%GPU_OK%"=="1" (set "EC=30" & goto END)
call :FIND_ENGINE
if not defined SEPPIA_EXE (
    call :PRINT_ENGINE_HELP
    if not defined DRY_RUN (
        echo [错误] 未找到可运行的 seppia.exe，无法启动引擎。
        set "EC=30"
        goto END
    )
    echo [提示] DryRun 模式继续：只生成启动文件，不真正启动引擎。
) else (
    echo [信息] 引擎路径：!SEPPIA_EXE!
    echo [信息] 引擎版本：!ENGINE_VER!
)

call :STAGE "2/5 模型定位（自动识别，或直接输入模型全路径）"
call :RESOLVE_MODEL
if not "%MODEL_OK%"=="1" (
    if "%EC%"=="0" set "EC=10"
    goto END
)
call :CHECK_SHARDS
if not "%SHARD_OK%"=="1" (
    if defined DRY_RUN (
        echo [警告] DryRun 继续生成文件，但真实启动前必须补齐缺失分片。
    ) else (
        echo [错误] 模型分片不完整，请等浏览器下载完成或换用其它模型。
        set "EC=20"
        goto END
    )
)

call :STAGE "3/5 运行参数（档位默认 / 菜单微调 / 环境变量覆盖）"
call :DETECT_PLE
call :DETECT_DRAFTER
set "PROFILE=turbo"
if defined SEPP_PROFILE set "PROFILE=!SEPP_PROFILE!"
call :NORM_PROFILE
if "%PROFILE_OK%"=="0" (set "EC=20" & goto END)
call :MENU_PROFILE
call :APPLY_PROFILE_DEFAULTS
if defined ARG_PORT set "K_PORT=%ARG_PORT%"
call :MENU_SCHEME
if defined SC_FAIL (set "EC=20" & goto END)
call :MENU_QUICKSTART
if not "%QS_OK%"=="1" (
    call :MENU_DRAFTER
    call :MENU_CONTEXT
    call :MENU_KV
    call :MENU_VRAM
    call :MENU_HOST_PLE
    call :MENU_EFFORT
    call :MENU_KV_DISK
    call :MENU_PORT
)
call :APPLY_ENV_OVERRIDES
call :VALIDATE
if not "%VALID_OK%"=="1" (
    if "%EC%"=="0" set "EC=20"
    goto END
)

call :STAGE "4/5 生成启动文件（可独立双击复用）"
call :PREP_WORK
if not "%WORK_OK%"=="1" (set "EC=80" & goto END)
call :WRITE_LAUNCH
if not "%WRITE_OK%"=="1" (set "EC=80" & goto END)
call :PRINT_SUMMARY

if defined DRY_RUN (
    echo [信息] DryRun 完成：启动文件已写好，未启动引擎。
    set "EC=0"
    goto END
)

call :STAGE "5/5 启动引擎并等待就绪"
call :PORT_BUSY_CHECK
if "%PORT_BUSY%"=="1" (
    echo [错误] 端口 !K_PORT! 已被占用。请换端口，或先关闭占用它的服务。
    set "EC=20"
    goto END
)
if "!K_FOREGROUND!"=="1" (
    echo [信息] 前台启动：本窗口将运行 seppia，按 Ctrl+C 可停止。
    echo [信息] 聊天页面：http://127.0.0.1:!K_PORT!/
    call "!LAUNCH_BAT!"
    set "RUN_RC=!ERRORLEVEL!"
    if not "!RUN_RC!"=="0" (
        echo [警告] seppia 已退出，返回码 !RUN_RC!（上方日志为具体原因）。
        set "EC=80"
    ) else (
        echo [信息] seppia 正常退出。
        set "EC=0"
    )
    goto END
)

start "Seppia Qwen4 服务窗口" "%ComSpec%" /d /k call "!LAUNCH_BAT!"
call :WAIT_READY
if not "%READY_OK%"=="1" goto END
if not defined SEPP_NO_BROWSER (
    start "" "http://127.0.0.1:!K_PORT!/"
)
set "EC=0"
goto END

:END
popd >nul 2>&1
if not defined ARGMODE if not defined NO_PAUSE pause
endlocal & endlocal & exit /b %EC%

rem =====================================================================
rem  Subroutines
rem =====================================================================

:STAGE
echo.
echo ------------------------------------------------------------
echo  %~1
echo ------------------------------------------------------------
goto :eof

:BANNER
if defined QUIET goto :eof
echo =====================================================================
echo  Seppia sm_86 / Qwen4-35B-A3B 启动器  V1.0
echo  引擎：snenging/seppia-sm86（同一二进制支持 Qwen4-35B-A3B MoE）
echo  目标硬件：RTX 3080 Ti 12 GB 显存 + 96 GB 系统内存
echo  思路：热专家进显存（LRU），冷专家溢出到锁页内存；PLE 表走主机内存
echo  许可：引擎 BUSL-1.1，商用有营收门槛，请先阅读 LICENSE
echo =====================================================================
goto :eof

:HELP
echo 用法：%TOOL% [模型路径或目录] [选项]
echo.
echo 交互方式（直接双击）：
echo   自动扫描本机 Qwen4-35B-A3B 的 GGUF 主模型，列出候选后：
echo     输入编号回车   选中对应候选
echo     直接回车       选第 1 个候选
echo     直接粘贴路径   手动输入 .gguf 全路径，或模型所在文件夹路径（支持把文件拖进窗口）
echo     输入 q         取消退出
echo.
echo 位置参数：
echo   "D:\models\Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf"   指定模型全路径（传第 1 分片）
echo   "D:\models\ud"                                            指定文件夹，自动找里面主模型
echo 命名参数：
echo   /Model 全路径.gguf      显式指定模型路径（或直接用位置参数给路径，命令行里避免用等号写法）
echo   /Port 端口号            指定服务端口（默认 8100）
echo   /Drafter 方案           直接指定草稿方案（1-6 或 mtp/dflash2/tree/hybrid-df2/hybrid/none），不弹方案菜单
echo   /Quick                  自动选第 1 个候选且不弹菜单，直接按当前档位默认参数启动
echo   /DryRun                 只生成并打印启动文件与命令，不启动引擎（检查参数用）
echo   /NoPause                结束时不暂停
echo   /Quiet                  只输出结果和错误
echo   /? 或 /help             显示本帮助
echo.
echo 环境变量覆盖（优先级高于菜单与默认值；SEPP_ 前缀是本启动器变量）：
echo   SEPP_EXE            seppia.exe 完整路径
echo   SEPP_MODEL          主模型路径（等同位置参数）
echo   SEPP_MODEL_DIR      额外加入自动扫描的模型目录
echo   SEPP_PLE            外部 PLE n-gram 表 .gguf 路径（模型第 2 分片自带时无需设置）
echo   SEPP_PROFILE        turbo（默认极速）/ balance（均衡）/ long（长上下文）
echo   SEPP_DRAFTER        草稿器类型：mtp（默认）/ dflash2 / hybrid / suffix / auto / none（设置后跳过方案菜单）
echo   SEPP_USE_DF2        配合 SEPP_DRAFTER=hybrid 使用：1 = hybrid 也用 DFlash2 权重（即 DFlash2+Suffix）；0 = MTP+Suffix
echo   SEPP_DRAFTER_PATH   DFlash2 权重目录（需含 .safetensors）或草稿 .gguf 路径（默认会自动找 E:\seppia\dflash2-qwen4 等目录）
echo   SEPP_DRAFT_TOKENS   草稿 token 数 1-7 或 auto（默认 7；auto = 不传 --draft-tokens，由引擎按草稿器决定窗口）
echo   SEPP_KV             KV 量化：seal2 / seal4 / seal42 / seal3 / int8 / fp8 / bf16
echo   SEPP_CTX            上下文长度（默认 16384；可选 32768、65536、131072）
echo   SEPP_PREFILL        prefill-chunk：512 / 1024 / 2048 / 4096 / 8192
echo   SEPP_VRAM_BUDGET    显存预算：auto（默认）或带单位大小，如 10gb
echo   SEPP_VRAM_RESERVE   显存安全余量，默认 512mb
echo   SEPP_MOE_HOST       主机内存专家预算：auto / off / 如 24gb
echo   SEPP_SPILL_MODE     溢出专家模式：auto / hybrid / gpu
echo   SEPP_KV_HOST_BUDGET 锁页内存给 KV 前缀停放的预算，默认 2gb（挤太多会抢专家锁页额度）
echo   SEPP_PLE_IO         PLE 表读取：auto（默认，实测自动选 ram）/ ram / mmap / direct
echo   SEPP_LMHEAD_Q6      on / off（把 lm_head 压到 Q6_K 换专家槽位，默认 on）
echo   SEPP_EFFORT         思考强度：none / minimal / low（默认）/ medium / high
echo   SEPP_PORT           端口（默认 8100）
echo   SEPP_KV_DISK        off（默认）/ auto / 目录路径（开启 NVMe L3 前缀缓存）
echo   SEPP_KV_DISK_BUDGET L3 磁盘缓存预算，默认 32gb
echo   SEPP_HOST_PIN_MB    锁页内存上限 MiB（默认自动设为 65536，适配 96GB 内存机器）
echo   SEPP_FOREGROUND     1 = 当前窗口前台运行（默认另开服务窗口）
echo   SEPP_NO_BROWSER     1 = 就绪后不自动打开浏览器
echo   SEPP_EXTRA_ARGS     追加给 seppia 的原样参数（自行注意空格与引号）
echo.
echo 退出码：0 成功   10 取消   20 输入无效   30 缺少能力（引擎/GPU）   50 就绪超时   80 启动失败
goto :eof

:CHECK_GPU
set "GPU_OK=0"
where nvidia-smi >nul 2>&1
if errorlevel 1 (
    echo [错误] 未找到 nvidia-smi，无法确认 NVIDIA 驱动状态。
    goto :eof
)
set "GPU_NAME="
set "VRAM_TOT_MB="
set "VRAM_FREE_MB="
for /f "usebackq tokens=1,2,3 delims=;" %%A in (`%PS_EXE% -NoProfile -Command "!B_NV!" ^<nul 2^>nul`) do (
    set "GPU_NAME=%%A"
    set "VRAM_TOT_MB=%%B"
    set "VRAM_FREE_MB=%%C"
)
if not defined GPU_NAME (
    echo [错误] nvidia-smi 查询失败。
    goto :eof
)
set "RAM_FREE_GB="
for /f "usebackq delims=" %%V in (`%PS_EXE% -NoProfile -Command "[math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB,1)" ^<nul 2^>nul`) do set "RAM_FREE_GB=%%~V"
echo [信息] 显卡：!GPU_NAME!（总显存 !VRAM_TOT_MB! MiB，当前空闲 !VRAM_FREE_MB! MiB）
echo [信息] 当前可用物理内存：!RAM_FREE_GB! GB（锁页专家权重与 PLE 表放在这里）
if !VRAM_TOT_MB! LSS 8000 echo [警告] 显存小于 8 GiB，本方案的 12G 参数需要再调低。
set "GPU_OK=1"
goto :eof

:FIND_ENGINE
set "SEPPIA_EXE="
set "ENGINE_VER="
set "SEPP_SCRIPTDIR=!SCRIPTDIR!"
for /f "usebackq tokens=1,* delims=;" %%A in (`%PS_EXE% -NoProfile -Command "!B_ENG!" ^<nul 2^>nul`) do (
    set "SEPPIA_EXE=%%A"
    set "ENGINE_VER=%%B"
)
if defined SEPP_EXE if not defined SEPPIA_EXE (
    echo [警告] SEPP_EXE 指定的引擎不可用（--version 未成功返回）：!SEPP_EXE!
)
goto :eof

:PRINT_ENGINE_HELP
echo.
echo [提示] 未找到 Seppia 预编译引擎。本脚本不自动下载 exe，请手动获取：
echo   1. 下载 sm86 分支预编译 zip（sm86-v0.8.2-r1，约 496 MB）：
echo      !SEPPIA_ZIP_URL!
echo      GitHub 直连慢时可用浏览器下载器或镜像加速工具复制该链接下载。
echo   2. 解压到 E:\seppia（支持解压后多一层版本目录，本脚本两种布局都会找）。
echo   3. 校验 zip（推荐）：
echo      certutil -hashfile "压缩包路径.zip" SHA256
echo      正确 SHA256 = !SEPPIA_ZIP_SHA!
echo      官方哈希清单：!SEPPIA_SUMS_URL!
echo   4. 注意：不要直接跑 fork 仓库里的 install.ps1，它指向的是上游 sfumato-ai/seppia。
echo   5. 放在其它位置也可以：先 set SEPP_EXE=D:\...\bin\seppia.exe 再运行本脚本。
goto :eof

:RESOLVE_MODEL
set "MODEL_OK=0"
set "MODEL="
set "EXPLICIT_MODEL="
if defined ARG_MODEL set "EXPLICIT_MODEL=!ARG_MODEL!"
if defined SEPP_MODEL set "EXPLICIT_MODEL=!SEPP_MODEL!"
if defined EXPLICIT_MODEL (
    set "MODEL_IN=!EXPLICIT_MODEL!"
    call :NORMALIZE_MODEL_IN
    if not "!NORM_OK!"=="1" (
        echo [错误] 指定的模型路径无效（!NORM_MSG!）。
        set "EC=20"
        goto :eof
    )
    set "MODEL=!NORM_PATH!"
    set "MODEL_OK=1"
    echo [信息] 使用指定模型：!MODEL!
    goto :eof
)
call :SCAN_MODELS
call :MENU_MODEL
goto :eof

:SCAN_MODELS
set "CAND_COUNT=0"
set "SCAN_DIRS=%SCRIPTDIR%;%SCRIPTDIR%\models;%SCRIPTDIR%\model"
if defined SEPP_MODEL_DIR set "SCAN_DIRS=!SCAN_DIRS!;!SEPP_MODEL_DIR!"
set "SCAN_DIRS=!SCAN_DIRS!;D:\Edge-Download;E:\Edge-Download;E:\Qwen4-35B-A3B;E:\Qwen4-35B-A3B\models;D:\models;E:\models;D:\Models;E:\Models;!USERPROFILE!\Downloads"
set "MODEL_DIRS=!SCAN_DIRS!"
for /f "usebackq tokens=1,* delims=;" %%A in (`%PS_EXE% -NoProfile -Command "!B_SCAN!" ^<nul 2^>nul`) do (
    set /a CAND_COUNT+=1
    set "CAND_!CAND_COUNT!=%%A"
    set "CAND_GB_!CAND_COUNT!=%%B"
)
goto :eof

:NORMALIZE_MODEL_IN
set "NORM_OK=0"
set "NORM_PATH="
set "NORM_MSG="
set "NORM_CODE="
for /f "usebackq tokens=1,* delims=;" %%A in (`%PS_EXE% -NoProfile -Command "!B_RESOLVE!" ^<nul 2^>nul`) do (
    if "%%A"=="OK" (set "NORM_OK=1" & set "NORM_PATH=%%B") else (set "NORM_OK=0" & set "NORM_CODE=%%B")
)
if "%NORM_OK%"=="1" goto :eof
if "%NORM_CODE%"=="NOT_FOUND" set "NORM_MSG=文件或目录不存在"
if "%NORM_CODE%"=="DIR_NOMODEL" set "NORM_MSG=该目录里没有 Qwen4-35B-A3B 的 .gguf 主模型（>1GB，已排除草稿/视觉/PLE 小文件）"
if "%NORM_CODE%"=="NOT_GGUF" set "NORM_MSG=只支持 .gguf 主模型文件，本 fork 主模型不支持 safetensors / EXL3"
if "%NORM_CODE%"=="NO_SHARD1" set "NORM_MSG=你给的是后续分片，且同目录找不到第 1 分片"
if not defined NORM_MSG set "NORM_MSG=路径解析失败（代码 !NORM_CODE!）"
goto :eof

:MENU_MODEL
set "FAILS=0"
if defined ARG_QUICK if !CAND_COUNT! GTR 0 (
    set "MODEL=!CAND_1!"
    set "MODEL_OK=1"
    echo [信息] Quick 模式自动选用第 1 个候选：!MODEL!
    goto :eof
)
if defined SEPP_QUICK if "!SEPP_QUICK!"=="1" if !CAND_COUNT! GTR 0 (
    set "MODEL=!CAND_1!"
    set "MODEL_OK=1"
    echo [信息] Quick 模式自动选用第 1 个候选：!MODEL!
    goto :eof
)
if !CAND_COUNT! GTR 0 (
    echo 自动识别到以下候选主模型（按 12G 适合度排序）：
    for /l %%I in (1,1,!CAND_COUNT!) do call :PRINT_CAND %%I
) else (
    echo [提示] 自动扫描目录未找到 Qwen4-35B-A3B 的 GGUF 主模型。
)
echo 输入方式：编号回车；直接回车选 1；直接粘贴 .gguf 全路径或文件夹路径；输入 q 取消。
:MMP_LOOP
call :READ_MM_IN
if not defined MM_IN (
    if !CAND_COUNT! GTR 0 (set "MM_IN=1") else (
        set /a FAILS+=1
        if !FAILS! GEQ 3 (
            echo [取消] 未收到有效路径输入。
            set "MODEL_OK=0" & set "EC=10" & goto :eof
        )
        echo [提示] 请输入模型 .gguf 全路径，或输入 q 取消。
        goto MMP_LOOP
    )
)
set "MM_IN=!MM_IN:"=!"
if /i "!MM_IN!"=="q" (
    echo [取消] 已取消选择模型。
    set "MODEL_OK=0" & set "EC=10" & goto :eof
)
set "MM_ISNUM=1"
for /f "delims=0123456789" %%A in ("!MM_IN!") do set "MM_ISNUM=0"
if "!MM_ISNUM!"=="1" (
    if !MM_IN! GEQ 1 if !MM_IN! LEQ !CAND_COUNT! (
        for /l %%I in (!MM_IN!,1,!MM_IN!) do set "MODEL=!CAND_%%I!"
        set "MODEL_OK=1"
        echo [信息] 已选候选模型：!MODEL!
        goto :eof
    )
    echo [警告] 编号超出范围（1 到 !CAND_COUNT!）。
    set /a FAILS+=1
    if !FAILS! GEQ 5 (set "MODEL_OK=0" & set "EC=20" & goto :eof)
    goto MMP_LOOP
)
set "MODEL_IN=!MM_IN!"
call :NORMALIZE_MODEL_IN
if "%NORM_OK%"=="1" (
    set "MODEL=!NORM_PATH!"
    set "MODEL_OK=1"
    echo [信息] 已选手动路径模型：!MODEL!
    goto :eof
)
echo [错误] 路径无效：!NORM_MSG!
set /a FAILS+=1
if !FAILS! GEQ 5 (
    echo [错误] 连续 5 次输入无效，放弃。
    set "MODEL_OK=0" & set "EC=20" & goto :eof
)
goto MMP_LOOP

:READ_MM_IN
setlocal DisableDelayedExpansion
set "MM_IN="
if defined IN_PROMPT (set /p "MM_IN=%IN_PROMPT%") else (set /p "MM_IN=请输入选择或模型路径：")
setlocal EnableDelayedExpansion
for /f "delims=" %%A in ("!MM_IN!") do (
    endlocal
    endlocal
    set "MM_IN=%%A"
    goto :eof
)
endlocal
endlocal
set "MM_IN="
goto :eof

:PRINT_CAND
set "IDX=%~1"
for /l %%I in (!IDX!,1,!IDX!) do set "CP=!CAND_%%I!" & set "CG=!CAND_GB_%%I!"
echo   !IDX!. [!CG! GB] !CP!
goto :eof

:CHECK_SHARDS
set "SHARD_OK=1"
set "SHARD2="
set "SHARD_TOTAL=1"
set "MISS_N=0"
set "HAS_CR=0"
set "CR_TXT="
for /f "usebackq tokens=1,* delims=;" %%A in (`%PS_EXE% -NoProfile -Command "!B_SHARDS!" ^<nul 2^>nul`) do (
    if "%%A"=="TOTAL" set "SHARD_TOTAL=%%B"
    if "%%A"=="SHARD2" set "SHARD2=%%B"
    if "%%A"=="MISS" (
        set /a MISS_N+=1
        set "MISS_!MISS_N!=%%B"
    )
    if "%%A"=="CR" (
        set "HAS_CR=1"
        set "CR_TXT=!CR_TXT! [%%B]"
    )
)
echo [信息] 主模型：!MODEL!（分片数：!SHARD_TOTAL!）
if !MISS_N! GTR 0 (
    set "SHARD_OK=0"
    echo [错误] 应有 !SHARD_TOTAL! 个分片，当前还缺 !MISS_N! 个：
    for /l %%I in (1,1,!MISS_N!) do call :PRINT_MISS %%I
)
if "%HAS_CR%"=="1" (
    echo [警告] 模型目录里检测到浏览器未下载完成的文件：!CR_TXT! 请等下载完成、后缀变成 .gguf 后再启动。
)
goto :eof

:PRINT_MISS
set "IDX=%~1"
for /l %%I in (!IDX!,1,!IDX!) do echo        !MISS_%%I!
goto :eof

:DETECT_PLE
set "PLE_PATH="
set "PLE_FROM="
if defined SEPP_PLE (
    if exist "!SEPP_PLE!" (
        set "PLE_PATH=!SEPP_PLE!"
        set "PLE_FROM=env"
    ) else (
        echo [警告] SEPP_PLE 指定的文件不存在：!SEPP_PLE!，忽略它继续自动查找。
    )
)
if not defined PLE_PATH (
    for %%D in ("!MODEL!") do set "MODEL_DIR=%%~dpD"
    set "MODEL_DIR=!MODEL_DIR:~0,-1!"
    for /f "usebackq tokens=1,* delims=;" %%A in (`%PS_EXE% -NoProfile -Command "!B_PLE!" ^<nul 2^>nul`) do if "%%A"=="EXT" set "PLE_PATH=%%B"
    if defined PLE_PATH set "PLE_FROM=ext"
)
if defined PLE_PATH (
    echo [信息] PLE n-gram 表（外部文件，通过 --ple-path 传入）：!PLE_PATH!
    goto :eof
)
if defined SHARD2 (
    echo [信息] PLE n-gram 表随第 2 分片提供，加载器自动读取（不传 --ple-path，实测正常）：
    echo        !SHARD2!
) else (
    echo [提示] 未发现独立 PLE 文件或第 2 分片；若启动报缺 PLE 权重，请设 SEPP_PLE 指定 PLE .gguf。
)
goto :eof

:DETECT_DRAFTER
set "DF2_FOUND=0"
set "DF2_PATH="
if defined SEPP_DRAFTER_PATH (
    set "DF_IN=!SEPP_DRAFTER_PATH!"
    for /f "usebackq tokens=1,* delims=;" %%A in (`%PS_EXE% -NoProfile -Command "!B_DF!" ^<nul 2^>nul`) do if "%%A"=="OK" set "DF2_PATH=%%B"
    if not defined DF2_PATH echo [警告] SEPP_DRAFTER_PATH 不是有效的草稿权重（目录需含 .safetensors，或为 .gguf）。
) else (
    set "DF_DIRS=E:\seppia\dflash2-qwen4;%SCRIPTDIR%\dflash2;E:\seppia\dflash2;E:\Qwen4-35B-A3B\dflash2;%SCRIPTDIR%;%SCRIPTDIR%\models;D:\Edge-Download;E:\Qwen4-35B-A3B"
    for /f "usebackq tokens=1,* delims=;" %%A in (`%PS_EXE% -NoProfile -Command "!B_DF!" ^<nul 2^>nul`) do if "%%A"=="OK" if not defined DF2_PATH set "DF2_PATH=%%B"
)
if defined DF2_PATH (
    set "DF2_FOUND=1"
    echo [信息] 找到 DFlash2 草稿权重：!DF2_PATH!
) else (
    echo [信息] 未找到完整 DFlash2 权重（如只有 config/README 不算）。默认走模型内置原生 MTP，无需额外下载。
)
goto :eof

:NORM_PROFILE
set "PROFILE_OK=0"
if /i "%PROFILE%"=="turbo" (set "PROFILE=turbo" & set "PROFILE_OK=1")
if /i "%PROFILE%"=="1" (set "PROFILE=turbo" & set "PROFILE_OK=1")
if /i "%PROFILE%"=="balance" (set "PROFILE=balance" & set "PROFILE_OK=1")
if /i "%PROFILE%"=="2" (set "PROFILE=balance" & set "PROFILE_OK=1")
if /i "%PROFILE%"=="long" (set "PROFILE=long" & set "PROFILE_OK=1")
if /i "%PROFILE%"=="3" (set "PROFILE=long" & set "PROFILE_OK=1")
if "%PROFILE_OK%"=="0" echo [错误] SEPP_PROFILE 只能是 turbo / balance / long。
goto :eof

:MENU_PROFILE
if defined SEPP_PROFILE goto :eof
if defined ARG_QUICK goto :eof
if defined SEPP_QUICK if "!SEPP_QUICK!"=="1" goto :eof
:MP_LOOP
echo.
echo 选择参数档位（默认值来自本机 3080Ti 12G + 96G 实测）：
echo   1. turbo   极速档（默认）：kv=seal2，ctx=16K，默认原生 MTP k7，下一步可换草稿方案
echo   2. balance 均衡档：kv=seal4（近无损 KV），ctx=32K
echo   3. long    长上下文档：kv=seal2，ctx=128K，prefill-chunk=1024，MTP 草稿省显存
set "MP_IN="
set /p "MP_IN=档位 [1/2/3，回车默认当前 !PROFILE!]："
if not defined MP_IN goto :eof
set "MP_TRY=!MP_IN!"
if /i "!MP_TRY!"=="turbo" set "MP_IN=1"
if /i "!MP_TRY!"=="balance" set "MP_IN=2"
if /i "!MP_TRY!"=="long" set "MP_IN=3"
if "!MP_IN!"=="1" (set "PROFILE=turbo" & goto :eof)
if "!MP_IN!"=="2" (set "PROFILE=balance" & goto :eof)
if "!MP_IN!"=="3" (set "PROFILE=long" & goto :eof)
echo [错误] 请输入 1、2 或 3。
goto MP_LOOP

:APPLY_PROFILE_DEFAULTS
set "K_KV=seal2"
set "K_CTX=16384"
set "K_PREFILL=1024"
set "K_DRAFTER=mtp"
set "K_DRAFT_TOKENS=7"
set "K_USE_DF2=0"
set "K_VRAM_BUDGET=auto"
set "K_VRAM_RESERVE=512mb"
set "K_MOE_HOST=auto"
set "K_SPILL=auto"
set "K_KV_HOST=2gb"
set "K_PLE_IO=auto"
set "K_LMQ6=on"
set "K_EFFORT=low"
set "K_KVDISK=off"
set "K_KVDISK_BUDGET=32gb"
set "K_PORT=8100"
if not defined K_FOREGROUND set "K_FOREGROUND=0"
if "%PROFILE%"=="balance" (
    set "K_KV=seal4"
    set "K_CTX=32768"
)
if "%PROFILE%"=="long" (
    set "K_CTX=131072"
    set "K_PREFILL=1024"
)
goto :eof

:MENU_SCHEME
set "SC_FAIL="
if defined SEPP_DRAFTER goto :eof
if defined ARG_DRAFTER (
    set "SC_IN=!ARG_DRAFTER!"
    call :APPLY_SCHEME_CHOICE
    if not "!SC_OK!"=="1" (
        echo [错误] /Drafter 只支持 1-6 或 mtp / dflash2 / tree / hybrid-df2 / hybrid / none。
        set "SC_FAIL=1"
    )
    goto :eof
)
if defined ARG_QUICK goto :eof
if defined SEPP_QUICK if "!SEPP_QUICK!"=="1" goto :eof
goto MENU_SCHEME_BODY

:MENU_SCHEME_BODY
:MS_LOOP
echo.
echo 选择草稿加速方案（投机解码方式，决定 decode 速度与接受率稳定性）：
if "!DF2_FOUND!"=="1" (echo   [已自动检测到 DFlash2 权重：!DF2_PATH!]) else (echo   [未自动检测到 DFlash2 权重：选 2/3/4 时可手动粘贴路径])
echo   1. 原生 MTP k7（内置权重，实测最快最稳）   ：--drafter mtp --draft-tokens 7
echo   2. DFlash2 线性草稿（窗口 T^<=7）           ：--drafter dflash2 --draft-tokens 6
echo   3. Tree-DFlash2 树状草稿（窗口 T^<=8）       ：--drafter dflash2 --draft-tokens 7
echo   4. DFlash2 + Suffix 混合草稿（窗口 T^<=7）   ：--drafter hybrid --drafter-path ^<DF2^> --draft-tokens 6
echo   5. MTP + Suffix 自适应混合（原生自适应窗）  ：--drafter hybrid（不传路径与 k）
echo   6. 不用草稿（纯自回归基线）                  ：--drafter none
set "MS_DEF=1"
if "!K_DRAFTER!"=="mtp" set "MS_DEF=1"
if "!K_DRAFTER!"=="none" set "MS_DEF=6"
if "!K_DRAFTER!"=="dflash2" if "!K_DRAFT_TOKENS!"=="6" set "MS_DEF=2"
if "!K_DRAFTER!"=="dflash2" if "!K_DRAFT_TOKENS!"=="7" set "MS_DEF=3"
if "!K_DRAFTER!"=="hybrid" if "!K_USE_DF2!"=="1" set "MS_DEF=4"
if "!K_DRAFTER!"=="hybrid" if not "!K_USE_DF2!"=="1" set "MS_DEF=5"
set "MS_IN="
set /p "MS_IN=方案 [1-6，回车默认 !MS_DEF!]："
if not defined MS_IN set "MS_IN=!MS_DEF!"
set "SC_IN=!MS_IN!"
call :APPLY_SCHEME_CHOICE
if "!SC_OK!"=="1" goto :eof
echo [错误] 请输入 1-6 之间的编号，或 mtp / dflash2 / tree / hybrid-df2 / hybrid / none。
goto MS_LOOP

:APPLY_SCHEME_CHOICE
set "SC_OK=0"
set "SC_TRY=!SC_IN!"
for /f "tokens=* delims= " %%T in ("!SC_TRY!") do set "SC_TRY=%%T"
if not defined SC_TRY goto :eof
if /i "!SC_TRY!"=="mtp" set "SC_TRY=1"
if /i "!SC_TRY!"=="dflash2" set "SC_TRY=2"
if /i "!SC_TRY!"=="df2" set "SC_TRY=2"
if /i "!SC_TRY!"=="tree" set "SC_TRY=3"
if /i "!SC_TRY!"=="treedf2" set "SC_TRY=3"
if /i "!SC_TRY!"=="tdf2" set "SC_TRY=3"
if /i "!SC_TRY!"=="dflash2+suffix" set "SC_TRY=4"
if /i "!SC_TRY!"=="df2suffix" set "SC_TRY=4"
if /i "!SC_TRY!"=="hybrid-df2" set "SC_TRY=4"
if /i "!SC_TRY!"=="hybrid" set "SC_TRY=5"
if /i "!SC_TRY!"=="mtphybrid" set "SC_TRY=5"
if /i "!SC_TRY!"=="mtp+suffix" set "SC_TRY=5"
if /i "!SC_TRY!"=="none" set "SC_TRY=6"
if /i "!SC_TRY!"=="off" set "SC_TRY=6"
if "!SC_TRY!"=="1" (set "K_DRAFTER=mtp" & set "K_DRAFT_TOKENS=7" & set "K_USE_DF2=0" & set "SC_OK=1" & goto :eof)
if "!SC_TRY!"=="2" (
    set "K_DRAFTER=dflash2" & set "K_DRAFT_TOKENS=6" & set "K_USE_DF2=1" & set "SC_OK=1"
    call :ENSURE_DF2
    goto :eof
)
if "!SC_TRY!"=="3" (
    set "K_DRAFTER=dflash2" & set "K_DRAFT_TOKENS=7" & set "K_USE_DF2=1" & set "SC_OK=1"
    call :ENSURE_DF2
    goto :eof
)
if "!SC_TRY!"=="4" (
    set "K_DRAFTER=hybrid" & set "K_DRAFT_TOKENS=6" & set "K_USE_DF2=1" & set "SC_OK=1"
    call :ENSURE_DF2
    goto :eof
)
if "!SC_TRY!"=="5" (set "K_DRAFTER=hybrid" & set "K_DRAFT_TOKENS=" & set "K_USE_DF2=0" & set "SC_OK=1" & goto :eof)
if "!SC_TRY!"=="6" (set "K_DRAFTER=none" & set "K_DRAFT_TOKENS=" & set "K_USE_DF2=0" & set "SC_OK=1" & goto :eof)
goto :eof

:ENSURE_DF2
if defined DF2_PATH if "!DF2_FOUND!"=="1" goto :eof
echo [提示] 自动目录中未找到完整 DFlash2 权重（目录需含 .safetensors，或为草稿 .gguf）。
set "IN_PROMPT=DFlash2 权重目录或 .gguf 路径（直接回车改用原生 MTP k7）："
call :READ_MM_IN
set "IN_PROMPT="
if not defined MM_IN goto DF_FB
set "DF_IN=!MM_IN:"=!"
set "DF_TRY="
for /f "usebackq tokens=1,* delims=;" %%A in (`%PS_EXE% -NoProfile -Command "!B_DF!" ^<nul 2^>nul`) do if "%%A"=="OK" set "DF_TRY=%%B"
if not defined DF_TRY goto DF_FB
set "DF2_PATH=!DF_TRY!"
set "DF2_FOUND=1"
echo [信息] 已使用手动指定的 DFlash2 权重：!DF2_PATH!
goto :eof
:DF_FB
echo [警告] 未获得有效 DFlash2 权重，本次自动回退为原生 MTP k7。
set "K_DRAFTER=mtp"
set "K_DRAFT_TOKENS=7"
set "K_USE_DF2=0"
goto :eof

:MENU_QUICKSTART
set "QS_OK=0"
if defined ARG_QUICK (set "QS_OK=1" & goto :eof)
if defined SEPP_QUICK if "!SEPP_QUICK!"=="1" (set "QS_OK=1" & goto :eof)
set "K_KTXT=!K_DRAFT_TOKENS!"
if not defined K_KTXT set "K_KTXT=引擎默认/无"
echo.
echo 当前将使用 !PROFILE! 档参数与所选草稿方案（回车直接按此启动；输入 n 进入逐项微调）：
echo   KV=!K_KV!  ctx=!K_CTX!  prefill-chunk=!K_PREFILL!  草稿器=!K_DRAFTER!（k=!K_KTXT!，use-df2=!K_USE_DF2!）
echo   显存预算=!K_VRAM_BUDGET!（余量 !K_VRAM_RESERVE!）  主机专家=!K_MOE_HOST!  KV停放内存=!K_KV_HOST!
echo   PLE I/O=!K_PLE_IO!  lm_head q6=!K_LMQ6!  effort=!K_EFFORT!  端口=!K_PORT!
set "Q_IN="
set /p "Q_IN=按此快速启动？ [Y/n]（默认 Y）："
if defined Q_IN if /i "!Q_IN!"=="n" goto :eof
set "QS_OK=1"
goto :eof

:MENU_DRAFTER
call :MENU_SCHEME_BODY
goto :eof

:MENU_CONTEXT
echo.
echo 上下文长度：1 8192  2 16384（实测最快）  3 32768  4 65536  5 131072  6 自定义
set "C_IN="
set /p "C_IN=选择 [1-6，回车默认当前 !K_CTX!]："
if not defined C_IN goto :eof
if "!C_IN!"=="1" (set "K_CTX=8192" & goto :eof)
if "!C_IN!"=="2" (set "K_CTX=16384" & goto :eof)
if "!C_IN!"=="3" (set "K_CTX=32768" & goto :eof)
if "!C_IN!"=="4" (set "K_CTX=65536" & goto :eof)
if "!C_IN!"=="5" (set "K_CTX=131072" & goto :eof)
if "!C_IN!"=="6" (
    set "C2_IN="
    set /p "C2_IN=输入上下文 token 数（如 32768）："
    if defined C2_IN set "K_CTX=!C2_IN!"
)
goto :eof

:MENU_KV
echo.
echo KV cache 量化：1 seal2（最省显存，实测最快）  2 seal4（近无损）  3 seal42  4 seal3  5 int8  6 fp8
set "KV_IN="
set /p "KV_IN=选择 [1-6，回车默认当前 !K_KV!]："
if not defined KV_IN goto :eof
if "!KV_IN!"=="1" set "K_KV=seal2"
if "!KV_IN!"=="2" set "K_KV=seal4"
if "!KV_IN!"=="3" set "K_KV=seal42"
if "!KV_IN!"=="4" set "K_KV=seal3"
if "!KV_IN!"=="5" set "K_KV=int8"
if "!KV_IN!"=="6" set "K_KV=fp8"
goto :eof

:MENU_VRAM
echo.
echo 显存预算 --vram-budget：1 auto（用空闲显存自动分配，实测可行）  2 10gb  3 10.5gb  4 9gb
set "VB_IN="
set /p "VB_IN=选择 [1-4，回车默认 !K_VRAM_BUDGET!]："
if not defined VB_IN goto VB_RES
if "!VB_IN!"=="2" set "K_VRAM_BUDGET=10gb"
if "!VB_IN!"=="3" set "K_VRAM_BUDGET=10.5gb"
if "!VB_IN!"=="4" set "K_VRAM_BUDGET=9gb"
:VB_RES
set "VR_IN="
set /p "VR_IN=显存安全余量 --vram-reserve（如 512mb、768mb，回车默认 !K_VRAM_RESERVE!）："
if defined VR_IN set "K_VRAM_RESERVE=!VR_IN!"
goto :eof

:MENU_HOST_PLE
echo.
echo 主机内存与 PLE（96G 内存充裕，关键是别被 KV 停放挤占专家锁页额度）：
set "MH_IN="
set /p "MH_IN=主机专家预算 --moe-host-budget（回车默认 !K_MOE_HOST!）："
if defined MH_IN set "K_MOE_HOST=!MH_IN!"
set "KH_IN="
set /p "KH_IN=KV 前缀停放锁页预算 --kv-host-budget（如 2gb、4gb、off，回车默认 !K_KV_HOST!）："
if defined KH_IN set "K_KV_HOST=!KH_IN!"
echo   PLE 表读取 --ple-io：1 auto（实测自动选 ram）  2 ram（强制内存）  3 mmap  4 direct（SSD 直读）
set "PI_IN="
set /p "PI_IN=选择 [1-4，回车默认 !K_PLE_IO!]："
if not defined PI_IN goto HP_SPILL
if "!PI_IN!"=="1" set "K_PLE_IO=auto"
if "!PI_IN!"=="2" set "K_PLE_IO=ram"
if "!PI_IN!"=="3" set "K_PLE_IO=mmap"
if "!PI_IN!"=="4" set "K_PLE_IO=direct"
:HP_SPILL
set "LM_IN="
set /p "LM_IN=lm_head 压到 Q6_K 省显存换专家槽位：1 开启  0 关闭 [回车默认 !K_LMQ6!]："
if "!LM_IN!"=="1" set "K_LMQ6=on"
if "!LM_IN!"=="0" set "K_LMQ6=off"
goto :eof

:MENU_EFFORT
echo.
echo 默认思考强度 --default-effort：1 low（默认）  2 none（不思考）  3 minimal  4 medium  5 high
set "EF_IN="
set /p "EF_IN=选择 [1-5，回车默认 !K_EFFORT!]："
if not defined EF_IN goto :eof
if "!EF_IN!"=="1" set "K_EFFORT=low"
if "!EF_IN!"=="2" set "K_EFFORT=none"
if "!EF_IN!"=="3" set "K_EFFORT=minimal"
if "!EF_IN!"=="4" set "K_EFFORT=medium"
if "!EF_IN!"=="5" set "K_EFFORT=high"
goto :eof

:MENU_KV_DISK
echo.
echo NVMe L3 前缀缓存 --kv-disk：1 关闭（默认）  2 auto（引擎默认目录）  3 指定目录（如 E:\seppia-kv）
set "KD_IN="
set /p "KD_IN=选择 [1-3，回车默认当前]："
if not defined KD_IN goto :eof
if "!KD_IN!"=="1" set "K_KVDISK=off"
if "!KD_IN!"=="2" set "K_KVDISK=auto"
if "!KD_IN!"=="3" (
    set "KD2_IN="
    set /p "KD2_IN=输入缓存目录（回车默认 E:\seppia-kv）："
    if not defined KD2_IN set "KD2_IN=E:\seppia-kv"
    set "K_KVDISK=!KD2_IN!"
)
goto :eof

:MENU_PORT
echo.
set "P_IN="
set /p "P_IN=服务端口（回车默认 !K_PORT!）："
if defined P_IN set "K_PORT=!P_IN!"
goto :eof

:APPLY_ENV_OVERRIDES
if defined SEPP_DRAFTER set "K_DRAFTER=!SEPP_DRAFTER!"
if defined SEPP_DRAFTER_PATH (
    set "DF_IN=!SEPP_DRAFTER_PATH!"
    set "DF_TRY="
    for /f "usebackq tokens=1,* delims=;" %%A in (`%PS_EXE% -NoProfile -Command "!B_DF!" ^<nul 2^>nul`) do if "%%A"=="OK" set "DF_TRY=%%B"
    if defined DF_TRY (set "DF2_PATH=!DF_TRY!" & set "DF2_FOUND=1")
)
if defined SEPP_USE_DF2 set "K_USE_DF2=!SEPP_USE_DF2!"
if defined SEPP_DRAFT_TOKENS set "K_DRAFT_TOKENS=!SEPP_DRAFT_TOKENS!"
if /i "!K_DRAFT_TOKENS!"=="auto" set "K_DRAFT_TOKENS="
if defined SEPP_KV set "K_KV=!SEPP_KV!"
if defined SEPP_CTX set "K_CTX=!SEPP_CTX!"
if defined SEPP_PREFILL set "K_PREFILL=!SEPP_PREFILL!"
if defined SEPP_VRAM_BUDGET set "K_VRAM_BUDGET=!SEPP_VRAM_BUDGET!"
if defined SEPP_VRAM_RESERVE set "K_VRAM_RESERVE=!SEPP_VRAM_RESERVE!"
if defined SEPP_MOE_HOST set "K_MOE_HOST=!SEPP_MOE_HOST!"
if defined SEPP_SPILL_MODE set "K_SPILL=!SEPP_SPILL_MODE!"
if defined SEPP_KV_HOST_BUDGET set "K_KV_HOST=!SEPP_KV_HOST_BUDGET!"
if defined SEPP_PLE_IO set "K_PLE_IO=!SEPP_PLE_IO!"
if defined SEPP_LMHEAD_Q6 set "K_LMQ6=!SEPP_LMHEAD_Q6!"
if defined SEPP_EFFORT set "K_EFFORT=!SEPP_EFFORT!"
if defined SEPP_PORT set "K_PORT=!SEPP_PORT!"
if defined SEPP_KV_DISK set "K_KVDISK=!SEPP_KV_DISK!"
if defined SEPP_KV_DISK_BUDGET set "K_KVDISK_BUDGET=!SEPP_KV_DISK_BUDGET!"
if defined SEPP_FOREGROUND set "K_FOREGROUND=!SEPP_FOREGROUND!"
for %%V in (dflash2 mtp none hybrid suffix auto) do if /i "!K_DRAFTER!"=="%%V" set "K_DRAFTER=%%V"
if /i "!K_USE_DF2!"=="true" set "K_USE_DF2=1"
if /i "!K_USE_DF2!"=="false" set "K_USE_DF2=0"
if defined SEPP_DRAFTER_PATH if not defined SEPP_USE_DF2 if "!K_DRAFTER!"=="hybrid" set "K_USE_DF2=1"
if "!K_DRAFTER!"=="mtp" set "K_USE_DF2=0"
if "!K_DRAFTER!"=="none" set "K_USE_DF2=0"
if "!K_DRAFTER!"=="dflash2" set "K_USE_DF2=1"
for %%V in (seal2 seal4 seal42 seal3 int8 fp8 bf16) do if /i "!K_KV!"=="%%V" set "K_KV=%%V"
for %%V in (auto ram mmap direct) do if /i "!K_PLE_IO!"=="%%V" set "K_PLE_IO=%%V"
for %%V in (auto hybrid gpu) do if /i "!K_SPILL!"=="%%V" set "K_SPILL=%%V"
if /i "!K_LMQ6!"=="on" set "K_LMQ6=on"
if /i "!K_LMQ6!"=="off" set "K_LMQ6=off"
goto :eof

:VALIDATE
set "VALID_OK=0"
set "BADMSG="
set "D_OK="
for %%V in (dflash2 mtp none hybrid suffix auto) do if "!K_DRAFTER!"=="%%V" set "D_OK=1"
if not defined D_OK set "BADMSG=草稿器只支持 mtp / dflash2 / hybrid / suffix / auto / none"
if not defined BADMSG if not "!K_USE_DF2!"=="0" if not "!K_USE_DF2!"=="1" set "BADMSG=use-df2（SEPP_USE_DF2）只能是 0 或 1"
set "KV_OK="
for %%V in (seal2 seal4 seal42 seal3 int8 fp8 bf16) do if "!K_KV!"=="%%V" set "KV_OK=1"
if not defined KV_OK if not defined BADMSG set "BADMSG=KV 量化只支持 seal2/seal4/seal42/seal3/int8/fp8/bf16（k8v4 为 Inkling 专用）"
if not defined BADMSG call :CHK_INT "!K_CTX!" 1024 1048576
if not defined BADMSG if "!INT_OK!"=="0" set "BADMSG=上下文长度必须是 1024-1048576 的整数"
if not defined BADMSG (
    set "PF_OK="
    for %%V in (512 1024 2048 4096 8192) do if "!K_PREFILL!"=="%%V" set "PF_OK=1"
    if not defined PF_OK set "BADMSG=prefill-chunk 只支持 512 / 1024 / 2048 / 4096 / 8192"
)
if defined BADMSG goto VAL_PORT
if "!K_DRAFTER!"=="none" goto VAL_PORT
if not defined K_DRAFT_TOKENS goto VAL_PORT
call :CHK_INT "!K_DRAFT_TOKENS!" 1 7
if "!INT_OK!"=="0" set "BADMSG=草稿 token 数 k 必须是 1-7 的整数，或 auto / 留空用引擎默认"
:VAL_PORT
if not defined BADMSG call :CHK_INT "!K_PORT!" 1 65535
if not defined BADMSG if "!INT_OK!"=="0" set "BADMSG=端口必须是 1-65535 的整数"
if not defined BADMSG (
    set "LM_OK="
    for %%V in (on off) do if "!K_LMQ6!"=="%%V" set "LM_OK=1"
    if not defined LM_OK set "BADMSG=lm-head-q6 只能是 on 或 off"
)
if not defined BADMSG (
    set "PI_OK="
    for %%V in (auto ram mmap direct) do if "!K_PLE_IO!"=="%%V" set "PI_OK=1"
    if not defined PI_OK set "BADMSG=ple-io 只能是 auto / ram / mmap / direct"
)
if not defined BADMSG (
    set "SP_OK="
    for %%V in (auto hybrid gpu) do if "!K_SPILL!"=="%%V" set "SP_OK=1"
    if not defined SP_OK set "BADMSG=spill-mode 只能是 auto / hybrid / gpu"
)
if not defined BADMSG (
    call :CHK_SIZE "!K_VRAM_BUDGET!" auto
    if "!SIZE_OK!"=="0" set "BADMSG=vram-budget 格式不对（应如 auto / 10gb / 10500mb）"
)
if not defined BADMSG (
    call :CHK_SIZE "!K_VRAM_RESERVE!" 512mb
    if "!SIZE_OK!"=="0" set "BADMSG=vram-reserve 格式不对（应如 512mb / 768mb / off）"
)
if not defined BADMSG (
    call :CHK_SIZE "!K_MOE_HOST!" auto
    if "!SIZE_OK!"=="0" set "BADMSG=moe-host-budget 格式不对（应如 auto / off / 24gb）"
)
if not defined BADMSG (
    if /i "!K_KV_HOST!"=="off" (set "K_KV_HOST=off") else (
        call :CHK_SIZE "!K_KV_HOST!" 2gb
        if "!SIZE_OK!"=="0" set "BADMSG=kv-host-budget 格式不对（应如 2gb / off）"
    )
)
if defined BADMSG (
    echo [错误] 参数校验未通过：!BADMSG!
    set "EC=20"
    goto :eof
)
if "!K_DRAFTER!"=="dflash2" if "%DF2_FOUND%"=="0" (
    echo [警告] 指定 DFlash2 但未找到草稿权重，自动改用原生 MTP（避免启动即退出）。
    set "K_DRAFTER=mtp"
)
if "!K_DRAFTER!"=="dflash2" if not defined DF2_PATH (
    echo [警告] 缺少 DFlash2 权重路径，自动改用原生 MTP。
    set "K_DRAFTER=mtp" & set "K_DRAFT_TOKENS=7" & set "K_USE_DF2=0"
)
if "!K_DRAFTER!"=="hybrid" if "!K_USE_DF2!"=="1" if not defined DF2_PATH (
    echo [警告] hybrid 指定使用 DFlash2 但未找到权重，改用自适应 MTP + Suffix（不传 --drafter-path）。
    set "K_USE_DF2=0"
)
if "!K_DRAFTER!"=="dflash2" if not defined K_DRAFT_TOKENS set "K_DRAFT_TOKENS=6"
if "!K_DRAFTER!"=="hybrid" if "!K_USE_DF2!"=="1" if not defined K_DRAFT_TOKENS set "K_DRAFT_TOKENS=6"
set "QUANT=kv=!K_KV!"
if "!K_DRAFTER!"=="dflash2" set "QUANT=kv=!K_KV!,draft=int4"
if "!K_DRAFTER!"=="hybrid" if "!K_USE_DF2!"=="1" set "QUANT=kv=!K_KV!,draft=int4"
set "VALID_OK=1"
goto :eof

:CHK_INT
set "INT_OK=0"
set "V=%~1"
if not defined V goto :eof
for /f "delims=0123456789" %%A in ("!V!") do goto :eof
set "S=!V!"
:CHK_INT_LZ
if "!S:~0,1!"=="0" if not "!S:~1,1!"=="" (set "S=!S:~1!" & goto CHK_INT_LZ)
if !S! LSS %~2 goto :eof
if !S! GTR %~3 goto :eof
set "INT_OK=1"
goto :eof

:CHK_SIZE
rem %1 value, %2 allowed literal (auto / size). Sets SIZE_OK=1/0.
set "SIZE_OK=0"
set "SV=%~1"
if not defined SV goto :eof
if /i "!SV!"=="%~2" (set "SIZE_OK=1" & goto :eof)
if /i "!SV!"=="off" (set "SIZE_OK=1" & goto :eof)
set "SVL=!SV!"
set "SVL=!SVL:A=!"
set "SVL=!SVL:a=!"
set "SVL=!SVL:B=!"
set "SVL=!SVL:b=!"
set "SVL=!SVL:K=k!"
set "SVL=!SVL:M=m!"
set "SVL=!SVL:G=g!"
set "SVL=!SVL:T=t!"
echo(!SVL!| findstr /r /x /c:"[0-9][0-9]*k" /c:"[0-9][0-9]*m" /c:"[0-9][0-9]*g" /c:"[0-9][0-9]*t" /c:"[0-9][0-9]*\.[0-9][0-9]*k" /c:"[0-9][0-9]*\.[0-9][0-9]*m" /c:"[0-9][0-9]*\.[0-9][0-9]*g" /c:"[0-9][0-9]*\.[0-9][0-9]*t" >nul
if not errorlevel 1 set "SIZE_OK=1"
goto :eof

:PORT_BUSY_CHECK
set "PORT_BUSY=0"
set "CHECKP=!K_PORT!"
if not defined CHECKP set "CHECKP=8100"
set "PB_MODE=FALLBACK"
for /f "usebackq tokens=1,2 delims=;" %%A in (`%PS_EXE% -NoProfile -Command "!B_PORT!" ^<nul 2^>nul`) do (
    set "PB_MODE=%%A"
    if "%%A"=="BUSY" if "%%B"=="1" set "PORT_BUSY=1"
)
if "%PB_MODE%"=="BUSY" goto :eof
netstat -ano | findstr /r /c:":!CHECKP! " | findstr /i /c:"LISTENING" >nul 2>&1
if not errorlevel 1 set "PORT_BUSY=1"
goto :eof

:PREP_WORK
set "WORK_OK=0"
if defined SEPP_WORK (set "WORK=%SEPP_WORK%") else (set "WORK=%SCRIPTDIR%\seppia-run")
if not exist "!WORK!\" mkdir "!WORK!" >nul 2>&1
if not exist "!WORK!\" (
    echo [错误] 无法创建工作目录：!WORK!
    goto :eof
)
set "LAUNCH_BAT=!WORK!\seppia-qwen4-launch.bat"
set "PARAMS_TXT=!WORK!\launch-params.txt"
set "WORK_OK=1"
goto :eof

:WRITE_LAUNCH
set "WRITE_OK=0"
if not defined SEPPIA_EXE set "SEPPIA_EXE=%SCRIPTDIR%\seppia\bin\seppia.exe"
set "ARGS=serve "!MODEL!" --vram-budget "!K_VRAM_BUDGET!" --vram-reserve "!K_VRAM_RESERVE!" --moe-host-budget "!K_MOE_HOST!" --spill-mode "!K_SPILL!" --quant "!QUANT!" --lm-head-q6 "!K_LMQ6!" --ctx "!K_CTX!" --prefill-chunk "!K_PREFILL!" --embed-host on --no-vision --ple-io "!K_PLE_IO!" --kv-host-budget "!K_KV_HOST!""
if defined PLE_PATH set "ARGS=!ARGS! --ple-path "!PLE_PATH!""
set "ARGS=!ARGS! --drafter "!K_DRAFTER!""
if "!K_DRAFTER!"=="dflash2" if defined DF2_PATH set "ARGS=!ARGS! --drafter-path "!DF2_PATH!""
if "!K_DRAFTER!"=="hybrid" if "!K_USE_DF2!"=="1" if defined DF2_PATH set "ARGS=!ARGS! --drafter-path "!DF2_PATH!""
if not "!K_DRAFTER!"=="none" if defined K_DRAFT_TOKENS set "ARGS=!ARGS! --draft-tokens "!K_DRAFT_TOKENS!""
set "ARGS=!ARGS! --default-effort "!K_EFFORT!" --kv-disk "!K_KVDISK!""
if not "!K_KVDISK!"=="off" set "ARGS=!ARGS! --kv-disk-budget "!K_KVDISK_BUDGET!""
set "ARGS=!ARGS! --kv-grow on --port "!K_PORT!" --lang zh-CN"
if defined SEPP_EXTRA_ARGS set "ARGS=!ARGS! !SEPP_EXTRA_ARGS!"
>"!LAUNCH_BAT!" echo @echo off
>>"!LAUNCH_BAT!" echo chcp 936 ^>nul
>>"!LAUNCH_BAT!" echo title Seppia Qwen4-35B-A3B (port !K_PORT!)
>>"!LAUNCH_BAT!" echo set "SEPPIA_PRUNED_UNEMBED=0"
if defined SEPP_HOST_PIN_MB (>>"!LAUNCH_BAT!" echo set "SEPPIA_HOST_PIN_LIMIT_MB=!SEPP_HOST_PIN_MB!") else (>>"!LAUNCH_BAT!" echo set "SEPPIA_HOST_PIN_LIMIT_MB=65536")
>>"!LAUNCH_BAT!" echo setlocal EnableExtensions DisableDelayedExpansion
>>"!LAUNCH_BAT!" echo cd /d "!WORK!"
>>"!LAUNCH_BAT!" echo echo ================================================================
>>"!LAUNCH_BAT!" echo echo  Seppia Qwen4-35B-A3B 服务：http://127.0.0.1:!K_PORT!/ （OpenAI / Anthropic 兼容）
>>"!LAUNCH_BAT!" echo echo  停止服务：在本窗口按 Ctrl+C，或直接关闭本窗口。
>>"!LAUNCH_BAT!" echo echo ================================================================
>>"!LAUNCH_BAT!" echo "!SEPPIA_EXE!" !ARGS!
>>"!LAUNCH_BAT!" echo set "RC=%%errorlevel%%"
>>"!LAUNCH_BAT!" echo echo.
>>"!LAUNCH_BAT!" echo echo [seppia] 引擎进程已退出，返回码 %%errorlevel%%（上方日志为原因）。
>>"!LAUNCH_BAT!" echo pause
if not exist "!LAUNCH_BAT!" (
    echo [错误] 写入启动文件失败：!LAUNCH_BAT!
    goto :eof
)
>"!PARAMS_TXT!" echo # Generated by seppia-start-qwen4_V1.cmd
>>"!PARAMS_TXT!" echo # model = !MODEL!
>>"!PARAMS_TXT!" echo # profile = !PROFILE!, drafter = !K_DRAFTER!, kv = !K_KV!, ctx = !K_CTX!
>>"!PARAMS_TXT!" echo "!SEPPIA_EXE!" !ARGS!
set "WRITE_OK=1"
goto :eof

:PRINT_SUMMARY
echo.
echo 启动摘要：
echo   引擎      ：!SEPPIA_EXE!
echo   模型      ：!MODEL!
echo   KV / 上下文：kv=!K_KV!  ctx=!K_CTX!  prefill-chunk=!K_PREFILL!
set "K_KTXT=!K_DRAFT_TOKENS!"
if not defined K_KTXT set "K_KTXT=引擎默认/无"
echo   草稿器    ：!K_DRAFTER!（k=!K_KTXT!  use-df2=!K_USE_DF2!）
if "!K_DRAFTER!"=="dflash2" echo   草稿路径  ：!DF2_PATH!
if "!K_DRAFTER!"=="hybrid" if "!K_USE_DF2!"=="1" echo   草稿路径  ：!DF2_PATH!
echo   显存 / 内存：vram-budget=!K_VRAM_BUDGET!  reserve=!K_VRAM_RESERVE!  moe-host=!K_MOE_HOST!  kv-host=!K_KV_HOST!
echo   PLE       ：io=!K_PLE_IO!  外部路径=!PLE_PATH!（留空表示随模型第 2 分片读取）
echo   其它      ：lm-head-q6=!K_LMQ6!  effort=!K_EFFORT!  kv-disk=!K_KVDISK!  端口=!K_PORT!
echo   启动脚本  ：!LAUNCH_BAT!
echo   参数清单  ：!PARAMS_TXT!
echo 访问入口（引擎就绪后）：
echo   内置聊天 UI  : http://127.0.0.1:!K_PORT!/
echo   OpenAI 兼容  : http://127.0.0.1:!K_PORT!/v1/chat/completions  （base_url = http://127.0.0.1:!K_PORT!/v1）
echo   Anthropic    : http://127.0.0.1:!K_PORT!/v1/messages
goto :eof

:WAIT_READY
set "READY_OK=0"
set "WAIT_SEC=600"
if defined SEPP_READY_TIMEOUT set "WAIT_SEC=!SEPP_READY_TIMEOUT!"
echo [信息] 等待引擎就绪（实测本机权重加载+专家/PLE 锁页约 25-40 秒；首次冷盘会更久）...
set /a ELAPSED=0
:WR_LOOP
for /f "delims=" %%S in ('%PS_EXE% -NoProfile -Command "try{$r=Invoke-WebRequest -UseBasicParsing -Uri 'http://127.0.0.1:!K_PORT!/v1/models' -TimeoutSec 3;if($r.StatusCode -eq 200){'OK'}}catch{}" ^<nul 2^>nul') do if "%%S"=="OK" set "READY_OK=1"
if "%READY_OK%"=="1" goto WR_OK
if !ELAPSED! GEQ !WAIT_SEC! (
    echo [警告] 等待超过 !WAIT_SEC! 秒仍未就绪。请查看标题为 "Seppia Qwen4 服务窗口" 的窗口日志。
    set "EC=50"
    goto :eof
)
tasklist /fi "imagename eq seppia.exe" 2>nul | findstr /i /c:"seppia.exe" >nul
if errorlevel 1 (
    echo [错误] seppia.exe 进程已退出，启动失败。请查看 "Seppia Qwen4 服务窗口" 里的报错。
    echo        常见原因：其它程序占了显存（先关掉占显存的程序）、草稿权重不匹配、参数超出显存。
    set "EC=80"
    goto :eof
)
ping -n 11 127.0.0.1 >nul 2>&1
set /a ELAPSED+=10
set /a MOD30=!ELAPSED! %% 30
if !MOD30! EQU 0 echo [信息] 已等待 !ELAPSED! 秒，仍在加载中...
goto WR_LOOP
:WR_OK
echo [信息] 引擎已就绪：http://127.0.0.1:!K_PORT!/ （本启动器退出不影响服务，服务在独立窗口运行）
goto :eof
