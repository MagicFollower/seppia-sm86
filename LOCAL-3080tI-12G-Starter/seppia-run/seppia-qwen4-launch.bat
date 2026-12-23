@echo off
chcp 936 >nul
title Seppia Qwen4-35B-A3B (port 8100)
set "SEPPIA_PRUNED_UNEMBED=0"
set "SEPPIA_HOST_PIN_LIMIT_MB=65536"
setlocal EnableExtensions DisableDelayedExpansion
cd /d "E:\Qwen4-35B-A3B-1\seppia-run"
echo ================================================================
echo  Seppia Qwen4-35B-A3B 服务：http://127.0.0.1:8100/ （OpenAI / Anthropic 兼容）
echo  停止服务：在本窗口按 Ctrl+C，或直接关闭本窗口。
echo ================================================================
"E:\seppia\seppia-sm86-v0.8.2-r1\bin\seppia.exe" serve "D:\Edge-Download\Swift-Qwen4-35B-A3B-Uncensored-Heretic-UD-Q4_K_XL-00001-of-00002.gguf" --vram-budget "auto" --vram-reserve "512mb" --moe-host-budget "auto" --spill-mode "auto" --quant "kv=seal2,draft=int4" --lm-head-q6 "on" --ctx "131072" --prefill-chunk "1024" --embed-host on --no-vision --ple-io "auto" --kv-host-budget "2gb" --drafter "hybrid" --drafter-path "E:\seppia\dflash2-qwen4" --draft-tokens "6" --default-effort "low" --kv-disk "off" --kv-grow on --port "8100" --lang zh-CN
set "RC=%errorlevel%"
echo.
echo [seppia] 引擎进程已退出，返回码 %errorlevel%（上方日志为原因）。
pause
