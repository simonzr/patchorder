"""First LLM call: Python -> LiteLLM gateway -> llama-server.

The code only knows the gateway (OpenAI-compatible API on port 4000) and the
model name "local". Which backend answers is LiteLLM's business (see
deploy/compose/litellm/config.yaml).

Usage, with the stack running (`make up`):

    uv run python scripts/first_llm_call.py
    uv run python scripts/first_llm_call.py "Explain CVE-2021-44228 in one sentence."
"""

from __future__ import annotations

import os
import sys
import time
from pathlib import Path

from openai import OpenAI

GATEWAY_URL = os.environ.get("LITELLM_URL", "http://127.0.0.1:4000")
MODEL = "local"
ENV_FILE = Path(__file__).resolve().parent.parent / ".env"

# Qwen3 "thinks" before answering by default; /no_think skips that for a quick test.
DEFAULT_PROMPT = "In one sentence, what is a software bill of materials (SBOM)? /no_think"


def read_master_key() -> str:
    """LITELLM_MASTER_KEY from the environment, else from the repo's .env file."""
    key = os.environ.get("LITELLM_MASTER_KEY")
    if key:
        return key
    if ENV_FILE.exists():
        for line in ENV_FILE.read_text().splitlines():
            name, sep, value = line.partition("=")
            if sep and name.strip() == "LITELLM_MASTER_KEY":
                return value.strip().strip("\"'")
    sys.exit("LITELLM_MASTER_KEY not set and not found in .env")


def main() -> None:
    prompt = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_PROMPT
    client = OpenAI(base_url=f"{GATEWAY_URL}/v1", api_key=read_master_key())

    start = time.perf_counter()
    first_token_at: float | None = None
    parts: list[str] = []
    usage = None

    # Streaming lets us see the two phases apart: time to first token is mostly
    # prompt processing, the rest is generation.
    stream = client.chat.completions.create(
        model=MODEL,
        messages=[{"role": "user", "content": prompt}],
        max_tokens=256,
        temperature=0.2,
        stream=True,
        stream_options={"include_usage": True},
    )
    for chunk in stream:
        if chunk.usage is not None:
            usage = chunk.usage
        if not chunk.choices:
            continue
        delta = chunk.choices[0].delta.content
        if delta:
            if first_token_at is None:
                first_token_at = time.perf_counter()
            parts.append(delta)
            print(delta, end="", flush=True)
    end = time.perf_counter()
    print()

    print("\n--- measures (end to end, through the gateway) ---")
    if first_token_at is not None:
        print(f"time to first token : {first_token_at - start:.2f} s")
    print(f"total time          : {end - start:.2f} s")
    if usage is not None:
        print(f"prompt tokens       : {usage.prompt_tokens}")
        print(f"completion tokens   : {usage.completion_tokens}")
        if first_token_at is not None and usage.completion_tokens > 1:
            rate = (usage.completion_tokens - 1) / (end - first_token_at)
            print(f"generation speed    : {rate:.1f} tokens/s")


if __name__ == "__main__":
    main()
