# ADR-0002: Local stack in one Compose file with profiles and a fixed memory budget

- Status: proposed
- Date: 2026-12-15

## Context
The local stack grows phase by phase: Postgres with pgvector, Neo4j and LiteLLM now, Airflow in
phase 1, Langfuse, Prometheus and Grafana in phase 5. The laptop has 16 GB of RAM; the Docker
Desktop VM is capped at about 10 GB and 3 CPUs (session 1), and llama-server (ADR-0001) runs
outside that VM. Running everything at once would swap and make every measurement meaningless.

## Decision
- One file, `deploy/compose/compose.yaml`, split into profiles: `core` (Postgres, Neo4j,
  LiteLLM), `ingest` (Airflow), `obs` (Langfuse, Prometheus, Grafana). The three profiles are
  never run together on this laptop.
- Every service gets a `mem_limit` and Neo4j an explicit heap and page cache, instead of
  auto-sizing:

  Measured with `make mem` on 2026-12-15, empty databases, after 10 LLM requests:

  | Service | Limit | Measured |
  | --- | --- | --- |
  | Postgres (pgvector) | 1 GiB | 106 MiB |
  | Neo4j (heap 512 MB to 1 GB, page cache 512 MB) | 2 GiB | 818 MiB |
  | LiteLLM | 1.5 GiB | 777 MiB idle, 1.16 GiB after the first request, flat after 10 |
  | llama-server, outside Docker (`-lm none`) | none | 1.8 GiB (1.7B), 3.1 GiB (4B) |
  | Total, core profile + 1.7B | | about 3.9 GiB |

  LiteLLM grows on its first request and then stays flat: no leak seen, but it runs at 77 % of
  its limit. If it is ever killed for memory, raise the limit to 2 GiB rather than tune it.
  The databases are empty: their real size is measured again once data is loaded (phase 1).

- One Postgres instance, one database per consumer (`patchorder`, `litellm`, later Airflow and
  Langfuse), created by `postgres/init.sql` on first start.
- Ports bind to 127.0.0.1 only; secrets live in a git-ignored `.env`, `.env.example` lists them.
- `make up` / `make down` are the entry points: they pass `.env` and start or stop llama-server.

## Alternatives considered
- One Compose file per phase: services and volumes would be duplicated, and running two phases
  together would mean juggling several files.
- No memory limits: Neo4j and the JVM size themselves from the VM's memory and take far more than
  needed; one service can starve the others.
- One Postgres container per consumer: about 100 to 200 MB more each, for isolation we do not need
  on a laptop. Kubernetes (phase 7) uses CloudNativePG and can split them there.
- k3d or Kubernetes from day one: closer to production, but slower to iterate on; it comes in
  phase 7 with Helm charts.

## Consequences
- Easier: a known, measured memory footprint; `make mem` shows it at any time.
- Harder: phases that need services from two profiles (for example Airflow writing to Postgres)
  must start `core` plus that profile and check the budget first.
- A shared Postgres means one restart affects every consumer, acceptable locally.
- `init.sql` only runs on an empty volume: adding a database later needs a manual step or a
  volume reset.
