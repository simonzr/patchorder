# ADR-0001: Local LLM inference with llama.cpp behind a LiteLLM gateway

- Status: proposed
- Date: 2026-12-15

## Context
PatchOrder needs an LLM to write sourced explanations of findings (phase 4) and to be evaluated
(phase 5). Until phase 8 (rented GPU), everything runs on a 16 GB Intel MacBook (Core i7-1068NG7,
4 cores, x86_64, integrated GPU only), which also hosts Postgres, Neo4j and later Airflow.
Constraints:

- No paid API in the default path: the tool must work air-gapped (phase 7), and evaluation runs
  must be cheap to repeat.
- RAM is shared with the rest of the stack (see ADR-0002), so the model must stay around 1 to 3 GB.
- No usable GPU: inference is CPU only, so generation speed is bound by memory bandwidth and the
  4 cores.
- Docker Desktop runs containers in a Linux VM capped at about 10 GB and 3 CPUs (session 1).
- The code must not change when the backend moves to vLLM on a GPU in phase 8.

## Decision
Run `llama-server` (llama.cpp, CPU build with Apple Accelerate BLAS, Metal off) natively on macOS,
serving Qwen3 1.7B and 4B quantised to Q4_K_M. The code never calls it directly: it calls a
LiteLLM proxy (OpenAI-compatible API, model name `local`), which forwards to llama-server today
and to vLLM in phase 8.

- Default model: Qwen3 1.7B (`make up`); 4B on demand (`make up MODEL=4B`) to check quality.
  The 1.7B generates twice as fast and leaves 1.3 GB more RAM to the stack.
- Settings: 4 threads (one per physical core), context 4096, one slot (`-np 1`), weights loaded
  with `-lm none` (see below).

Measurements on this laptop, 2026-12-15, `llama-bench -t 4` (CPU + BLAS), stack stopped:

| Model | Size on disk | Prompt processing pp512 | Generation tg128 |
| --- | --- | --- | --- |
| Qwen3-1.7B Q4_K_M | 1.19 GiB | 157 ± 13 tokens/s | 35.7 ± 0.7 tokens/s |
| Qwen3-4B Q4_K_M | 2.32 GiB | 59 ± 1 tokens/s | 16.1 ± 0.1 tokens/s |

With the stack running, the same benchmark lost 5 to 15 % (1.7B: 133 ± 25 and 32.2 tokens/s):
the containers compete for the same 4 cores. Benchmarks are run with the stack stopped.

End to end, Python -> LiteLLM -> llama-server (`scripts/first_llm_call.py`, 27-token prompt):

| Model | Time to first token | Generation |
| --- | --- | --- |
| 1.7B | 0.61 s | 32.5 to 37 tokens/s |
| 4B | 0.90 s | 16.8 tokens/s |

The gateway costs nothing measurable on generation; time to first token is prompt processing
(about 0.2 s for 1.7B) plus the HTTP hops through LiteLLM.

Memory of llama-server (RSS after one request of about 200 prompt tokens and 96 generated tokens, context 4096), by loading mode; pp and tg in tokens/s:

| Model | mmap + repack (default) | mmap, `--no-repack` | `-lm none` + repack (chosen) |
| --- | --- | --- | --- |
| 1.7B | 2 451 MiB, pp 158, tg 34.1 | 1 818 MiB, pp 69, tg 30.0 | 1 807 MiB, pp 164, tg 35.0 |
| 4B | 4 828 MiB, pp 66, tg 15.6 | 3 184 MiB, pp 29, tg 14.9 | 3 158 MiB, pp 65, tg 16.2 |

On x86, llama.cpp repacks Q4_K weights into a layout its AVX2 kernels read faster: prompt
processing is 2.3 times faster with it. With mmap, the original file pages stay resident beside
the repacked copy, so the weights sit in memory twice. `-lm none` reads the file instead of
mapping it: same speed, 0.6 GB (1.7B) to 1.6 GB (4B) less RAM, a few seconds more at start-up.

## Alternatives considered
- Ollama: easier to install, but it hides the llama.cpp build and flags (context size, threads,
  slots) that this project wants to understand and measure; it is itself built on llama.cpp.
- llama.cpp in a container: it would take its 1 to 3 GB and its CPUs out of the Docker VM's
  budget, which the databases already share, and lose Apple's Accelerate BLAS.
- llama.cpp with Metal on the integrated Intel GPU: not used, the integrated GPU is not expected
  to beat the CPU path for this size of model; not measured.
- vLLM locally: built for CUDA GPUs, no GPU here; it comes in phase 8.
- A hosted API (OpenAI, Anthropic): best quality, but cost on every eval run, data leaves the
  machine, and it breaks the air-gapped target.
- Qwen2.5 1.5B and 3B (the sizes first planned): replaced by Qwen3 1.7B and 4B, the current
  generation at a similar size, with a switch between thinking and non-thinking answers.
- Q8_0 or F16 instead of Q4_K_M: roughly two to four times more memory for a small quality gain
  at this size; the quality cost of Q4 is measured in phase 8.

## Consequences
- Easier: one OpenAI-compatible endpoint for all code; switching backend or model is a LiteLLM
  config change, not a code change. Requests can be logged and budgeted in one place.
- Harder: one more service to run and keep up (LiteLLM, with its own database), and llama-server
  lives outside Compose, so `make up` has to start it first.
- CPU only means slow long prompts: at about 160 tokens/s, a 3 000-token context costs some
  20 s before the first word with the 1.7B. Phase 4 must keep context packs small.
- Small models make mistakes: the agent design (deterministic verifier, constrained JSON output)
  must not rely on the model being right.
- To revisit in phase 8, when quality, latency and cost are compared on a real GPU.
