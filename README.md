# PatchOrder

PatchOrder takes an SBOM or a dependency list and returns vulnerabilities that are
prioritised, explained and sourced, each linked to the MITRE ATT&CK techniques it enables.

Design rule: the LLM never invents a fact. Version matching, scoring and graph queries are
deterministic; the LLM only explains what verifiable facts already say, and a verifier rejects
any claim without a source.

> Status: phase 0 (foundations). Nothing runs end to end yet.

## Development

Requires [uv](https://docs.astral.sh/uv/) and Python 3.12.

```bash
make setup   # install dependencies and the pre-commit hooks
make check   # ruff, mypy (strict) and pytest
```

## Layout

| Path | Contents |
| --- | --- |
| `src/patchorder/` | the package: `ingest`, `core`, `retrieval`, `agent`, `eval` |
| `dags/` | Airflow DAGs, one per data source (phase 1) |
| `dbt/` | silver and gold models (phase 1) |
| `deploy/` | Docker Compose profiles, Helm charts, Terraform |
| `docs/adr/` | architecture decision records |
| `docs/journal.md` | engineering journal, one entry per session |

## Licence

Apache 2.0, see [LICENSE](LICENSE).
