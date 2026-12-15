# Engineering journal

## Session 1 — 2026-12-13 — Project bootstrap

**What I built**
- Public repo `simonzr/patchorder`, `src/` layout managed by uv (`uv.lock` committed).
- Quality gate: ruff (lint + format), mypy strict, pytest; same checks in pre-commit and `make check`.
- `tests/unit/test_structure.py` guards the skeleton (folders, `.gitignore`, Makefile tabs).
- Docker Desktop VM capped: ~10 GB RAM, 3 CPUs (`docker info`).

**What I learned** (in my own words)
- Why a `src/` layout: the package is not importable just because I run Python from the repo
  root. Tests have to import the *installed* package, so a packaging mistake (a missing module, a
  wrong build config) breaks the tests instead of breaking users. It also keeps tests, scripts and
  data out of the package.
- What `uv.lock` guarantees: `pyproject.toml` declares ranges (`pytest>=9.2.0`); `uv.lock` pins
  the exact version and hash of every dependency, transitive ones included. It is committed, so
  my laptop, CI and anyone cloning the repo get the same environment (`uv sync`). Upgrading is an
  explicit act (`uv lock --upgrade`) that shows up in a diff.
- `.pre-commit-config.yaml` vs `pre-commit install`: the config file says *which* hooks run, at
  which pinned versions; it is versioned and shared. `pre-commit install` writes the script into
  `.git/hooks/pre-commit`, which git never commits or clones, so every clone must run it once
  (`make setup` does). Config without install = nothing runs on commit.
- Quality tools: ruff lints and formats (replaces flake8, isort, black); mypy `strict` checks
  types without running the code; pytest runs the tests; pre-commit runs the fast checks before
  each commit, `make check` runs everything.
- Why a public repo from day one: the commit history is the proof of the work (steady,
  incremental progress instead of one final dump). Being public also forces good hygiene from the
  first commit: licence, no secrets, data and models kept out by `.gitignore`.

**Decisions** (link the ADR if any)
-

**Open questions / next time**
-

## Session 2 — 2026-12-15 — Local LLM and core stack

**What I built**
- llama.cpp built from source (CPU + Apple Accelerate BLAS; this MacBook is an Intel i7, so no
  Metal). Models: Qwen3 1.7B and 4B, Q4_K_M GGUF.
- Compose profile `core` (`deploy/compose/compose.yaml`): Postgres 18 with pgvector, Neo4j 5,
  LiteLLM; memory limits on every service, ports on 127.0.0.1, secrets in `.env`.
- `make up` / `down` / `ps` / `mem` / `llm-up` / `llm-down` / `llm-logs`: llama-server runs
  natively and is started before the containers.
- `scripts/first_llm_call.py`: first call Python -> LiteLLM -> llama-server, streamed, with time
  to first token and generation speed.
- Measurements (stack stopped, 4 threads): 1.7B pp512 157 t/s, tg128 35.7 t/s; 4B pp512 59 t/s,
  tg128 16.1 t/s. End to end through the gateway: 1.7B 0.61 s to first token, ~33-37 t/s.
- Found that llama-server held the weights twice (repacked copy + mmap pages): `-lm none` cuts
  its RAM from 2.45 to 1.81 GiB (1.7B) and from 4.8 to 3.2 GiB (4B) at the same speed.
- Core stack + 1.7B: about 3.9 GiB in total.

**What I learned** (in my own words)
<!-- Draft: rewrite in your own words after explaining these back. -->
- Q4_K_M: weights stored on about 4.5 bits instead of 16. "K" = k-quants: weights grouped in
  blocks, each block with its own scale (and min), so precision follows the local range of values.
  "M" = medium mix: the most sensitive tensors keep more bits. The 1.7B model goes from about
  3.4 GB in F16 to 1.2 GB, with a small quality loss (to be measured in phase 8).
- Prompt processing vs generation: the prompt is processed in one pass, all tokens together, as
  big matrix products: it is compute-bound (157 t/s here). Generation produces one token at a
  time and must read all the weights for each token: it is memory-bandwidth-bound (35 t/s).
  Twice the weights (1.7B -> 4B) halves generation speed. Time to first token depends on the
  prompt length; total time mostly on the number of generated tokens.
- OpenAI-compatible gateway: LiteLLM exposes the OpenAI API in front of any backend. The code
  knows one URL and one model name (`local`); switching llama.cpp for vLLM or a hosted API is a
  config change. It is also the single place for keys, logs, budgets and retries.
- RSS is not the model size: KV cache for the context, compute buffers and, here, a second copy
  of the weights. Measure before believing.
- Benchmarks need a quiet machine: with the stack running, numbers were 5 to 15 % lower and
  noisier.

**Decisions** (link the ADR if any)
- [ADR-0001](adr/0001-local-llm-inference.md): llama.cpp native behind LiteLLM, Qwen3 1.7B
  Q4_K_M by default, `-lm none`.
- [ADR-0002](adr/0002-local-stack-and-memory-budget.md): one Compose file with profiles, fixed
  memory limits, one Postgres with one database per consumer.

**Open questions / next time**
- LiteLLM sits at 1.16 / 1.5 GiB after its first request: watch it, raise to 2 GiB if killed.
- Database sizes to measure again once data is loaded (phase 1).
