# Ollama CUDA on Intel macOS

[简体中文](#简体中文)

This distribution runs Ollama's llama.cpp server with the Hackintosh-cuda
backend. It requires Intel x86-64 macOS, a working NVIDIA macOS driver, and
an RTX 3080 10 GB. The bundled NVK is loaded by the runner process. The
validated model is Qwen3-8B Q4_K_M with 37/37 layers on CUDA0. The CUDA profile
uses a single-token GPU microbatch and disables synthetic warm-up. Performance
and compatibility for other models and cards require separate validation.

## Install and run

Check the ZIP's SHA-256 against the release page and extract it. In the
extracted directory, run:

```sh
bash ./install.sh
runner="$HOME/Library/Application Support/GeekAudio/Ollama-CUDA/current/ollama-cuda"
"$runner" serve
```

The CUDA launcher uses `127.0.0.1:11435` by default. Start a second terminal
and use the same launcher with your local GGUF model's Ollama name.

```sh
runner="$HOME/Library/Application Support/GeekAudio/Ollama-CUDA/current/ollama-cuda"
"$runner" run qwen3:8b-local
"$runner" ps
```

A successful GPU run lists a nonzero `size_vram` in `/api/ps`. The runner log
shows the selected CUDA device and GPU layer count. Use `bash ./install.sh
--check` to verify the installed files. The launcher accepts `OLLAMA_HOST`
if you need a different address. You can create a local model from a
Qwen GGUF by using a Modelfile with `FROM /absolute/path/to/model.gguf`
and running `"$runner" create qwen3:8b-local -f Modelfile`.

## Build the package

Build this fork from its release tag with Go 1.26.11. Use the corresponding
Ollama v0.40.21 macOS CLI archive for the native llama-server and GGML
libraries. The CUDA payload comes from Hackintosh-cuda v0.2.1.

```sh
CGO_ENABLED=1 go build -trimpath \
  -ldflags '-X github.com/ollama/ollama/version.Version=0.40.21-cuda.1' \
  -o build/ollama-cuda-fork .
bash scripts/stage-darwin-cuda.sh build/ollama-cuda-fork \
  /path/to/extracted-ollama-darwin /path/to/Hackintosh-cuda-v0.2.1 \
  v0.40.21-cuda.1 build/Ollama-CUDA-v0.40.21-cuda.1
```

[Ollama native runtime](https://github.com/ollama/ollama/releases/tag/v0.40.21) ·
[CUDA payload](https://github.com/GeekAudio/Hackintosh-cuda/releases/tag/v0.2.1) ·
[Qwen3-8B-Q4_K_M GGUF](https://huggingface.co/Qwen/Qwen3-8B-GGUF/blob/main/Qwen3-8B-Q4_K_M.gguf)

## 简体中文

此版本让 Ollama 的 llama.cpp 服务在 Intel x86-64 macOS 上使用
Hackintosh-cuda 后端。需要正常工作的 NVIDIA macOS 驱动及 RTX 3080 10 GB。
NVK 由推理进程加载。已验证 Qwen3-8B Q4_K_M 的 37/37 层都在 CUDA0 上。
CUDA 配置每个 GPU 微批处理一个 token，并关闭合成预热。其他模型及显卡需要单独验证。

校验下载的 ZIP，解压后执行 `bash ./install.sh`。安装目录是
`~/Library/Application Support/GeekAudio/Ollama-CUDA/current`。
用目录中的 `ollama-cuda serve` 启动服务，默认端口为 `11435`。
另开终端，通过同一个 `ollama-cuda` 启动已有模型，运行 `ollama-cuda ps` 查看
推理设备。服务日志包含 GPU 层数，`/api/ps` 的 `size_vram` 可核对显存占用。
如果还未导入模型，可用 Modelfile 的 `FROM` 指向 GGUF 的绝对路径，再运行
`ollama-cuda create qwen3:8b-local -f Modelfile`。

[安装及运行命令](#install-and-run) · [源码构建命令](#build-the-package)
