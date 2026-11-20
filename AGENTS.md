# AGENTS.md

## Start here

- On a fresh machine and clone, run `tools/bootstrap.sh --godot-bin` once to record the pinned Godot binary. Run `tools/validate.sh` for an initial baseline, before merging, or when changing shared validation or tooling.
- For AI-assisted work, run `tools/agent_map.sh <keyword>` before reading source. Follow its area and load the primary skill; add only guides needed when work crosses systems. Use `tools/agent_map.sh review` for reviews or `rules`/`conventions` for cross-cutting guidance. Human contributors can use the router when helpful. `.agents/skills/registry.tsv` owns skill metadata, routing rules, and area mappings; run `tools/agent_map.sh --sync` after editing it.
- For scoped tasks, use `tools/validate.sh --stage <name>` or `tools/test.sh --suite <Name>` for the checks relevant to the change.
- `./setup.sh` is the people entry (hook install plus interactive metadata walk). Agents run it only with approval because it changes the machine.
- Read only the references relevant to the task. `README.md` is for the human project overview; agents skip it unless the task concerns human-facing docs.

## Working agreements

- You are the owner and long-term maintainer of this codebase; its design is up to you.
- Make precise, scoped changes that preserve intended behavior and follow existing patterns. Update directly related documentation and validate the requested behavior.
- Ask before pushing, publishing, deleting or moving files outside the task, changing the machine, or touching vendored `addons/` or version pins. Keep required-but-untracked records such as `.godot-bin` out of commits.

## Reference guides

- [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md): change follow-ups, project guardrails, and which rules are shared safeguards, house-style defaults, or included-system contracts. Read the relevant sections for the task.
- [docs/STYLE.md](docs/STYLE.md): code conventions; load when writing or reviewing code.
- [docs/REVIEW.md](docs/REVIEW.md): review checklist; load when reviewing changes.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and [docs/MODULES.md](docs/MODULES.md): system relationships and file ownership; open when the task touches those systems.
- [.agents/skills/README.md](.agents/skills/README.md): skill catalog. The router selects one relevant skill; do not pre-read all skills.
