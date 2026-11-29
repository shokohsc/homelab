# llamacpp server

`llama.cpp` server (CUDA build) for the GGUF files in the `models` PVC.
Model presets live in [`config/config.ini`](config/config.ini) and are loaded
by the Deployment with `--models-preset /app/config.ini`.

## Hardware assumptions

The GPU is an **NVIDIA Tesla P40** (Pascal, `sm_61`, 24 GB), exposed through
the GPU time-slicer (`nvidia.com/gpu.shared`) on the primary Proxmox node.

- Pascal has **no BF16 support** and very low FP16 throughput. The global
  preset therefore uses a `q8_0` KV cache and disables flash attention.
  Flash attention needs an F16/BF16 KV cache and is a poor fit for this GPU.
- Context windows are set to each model's **native** length rather than
  artificially shortened. `n-gpu-layers = auto` plus `fit = on` make llama.cpp
  place layers so weights + KV cache + compute buffers fit VRAM, moving the
  remainder to CPU RAM. This preserves the full context window at the cost
  of some inference speed. The Deployment also reserves 2 GB via
  `--models-memory-margin 2048`.
- `kv-unified = true` and conservative `batch-size`/`ubatch-size` reduce
  peak memory further.

## Per-model settings

Context sizes are the native window of each model (not YaRN-extended):

| Preset (`model` field) | Native context | Cache | Notes |
| --- | ---: | --- | --- |
| `Gemma-4-E4B-Uncensored-HauhauCS-Aggressive-Q8_K_P` | 131072 | q8_0 | E4B is 128K; 256K is only the larger Gemma 4 variants |
| `Laya-Q8_0` | 8192 | q8_0 | trained 8K window |
| `Qwen3-8B-Q8_0` | 32768 | q8_0 | 128K would need YaRN |
| `Qwen3.6-35B-A3B-Q4_K_M` | 262144 | q8_0 | hybrid Gated DeltaNet, small KV cache |
| `Qwen3.8-27B-Q4_K_M` | 262144 | q4_0 | hybrid attention; q4_0 cache + `fit` |
| `llava-phi-3-mini-int4` | 4096 | q8_0 | phi-3-mini native 4K |
| `nomic-embed-text-v1.Q8_0` | 8192 | q8_0 | native 8K |
| `qwen2.5-coder-14b-instruct-q8_0` | 32768 | q8_0 | 128K would need YaRN |

The `config` ConfigMap is annotated for `stakater/Reloader`, so editing
`config.ini` restarts the pod with the new presets.
