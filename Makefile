.PHONY: setup lint test check up down ps mem llm-up llm-down llm-logs

setup:
	uv sync
	uv run pre-commit install

lint:
	uv run ruff check .
	uv run ruff format --check .
	uv run mypy .

test:
	uv run pytest

check: lint test

# --- Local stack: llama-server (native macOS) + Compose profile "core" ------

LLAMA_CPP_DIR ?= $(HOME)/Tools/llama.cpp
LLAMA_SERVER := $(LLAMA_CPP_DIR)/build/bin/llama-server
MODEL ?= 1.7B
MODEL_FILE := models/Qwen3-$(MODEL)-Q4_K_M.gguf
LLM_PORT ?= 8080
LLM_CTX ?= 4096
RUN_DIR := .run
LLM_PID := $(RUN_DIR)/llama-server.pid
LLM_LOG := $(RUN_DIR)/llama-server.log
COMPOSE := docker compose -f deploy/compose/compose.yaml --env-file .env --profile core

up: .env llm-up
	$(COMPOSE) up -d --wait

down:
	$(COMPOSE) down
	$(MAKE) llm-down

ps:
	$(COMPOSE) ps

# RAM actually used: containers inside the Docker VM, llama-server on macOS.
mem:
	docker stats --no-stream --format "table {{.Name}}\t{{.MemUsage}}"
	@if [ -f $(LLM_PID) ]; then \
		ps -o rss= -p $$(cat $(LLM_PID)) | awk '{printf "llama-server  %.0f MiB (RSS)\n", $$1/1024}'; \
	fi

# -lm none: read the weights into RAM instead of mmap. On this CPU llama.cpp repacks
# Q4_K weights for faster matmuls; with mmap the original pages stay resident too,
# so the model sits in memory twice (+0.6 GB for 1.7B, +1.6 GB for 4B). See ADR-0001.
llm-up:
	@test -x $(LLAMA_SERVER) || { echo "llama-server not found: $(LLAMA_SERVER)"; exit 1; }
	@test -f $(MODEL_FILE) || { echo "model not found: $(MODEL_FILE)"; exit 1; }
	@mkdir -p $(RUN_DIR)
	@if [ -f $(LLM_PID) ] && kill -0 $$(cat $(LLM_PID)) 2>/dev/null; then \
		echo "llama-server already running (pid $$(cat $(LLM_PID)))"; \
	else \
		nohup $(LLAMA_SERVER) -m $(MODEL_FILE) --alias local \
			--host 127.0.0.1 --port $(LLM_PORT) -c $(LLM_CTX) -np 1 -t 4 -lm none \
			> $(LLM_LOG) 2>&1 & echo $$! > $(LLM_PID); \
		echo "llama-server starting with $(MODEL_FILE) (pid $$(cat $(LLM_PID)), log $(LLM_LOG))"; \
	fi
	@for i in $$(seq 60); do \
		curl -sf http://127.0.0.1:$(LLM_PORT)/health > /dev/null && { echo "llama-server ready on 127.0.0.1:$(LLM_PORT)"; exit 0; }; \
		sleep 1; \
	done; echo "llama-server not ready after 60 s, see $(LLM_LOG)"; exit 1

llm-down:
	@if [ -f $(LLM_PID) ]; then \
		kill $$(cat $(LLM_PID)) 2>/dev/null && echo "llama-server stopped" || echo "llama-server was not running"; \
		rm -f $(LLM_PID); \
	else \
		echo "llama-server is not running"; \
	fi

llm-logs:
	tail -f $(LLM_LOG)

.env:
	@echo "missing .env: run 'cp .env.example .env' and set the passwords"; exit 1
