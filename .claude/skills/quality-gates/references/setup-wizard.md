# Setup Wizard — Step-by-Step Execution

> **EXECUTION CONTRACT:**
> 1. Steps execute in strict order. Do NOT skip or reorder.
> 2. Steps marked **[BLOCKING]** require a tool call or user response before advancing.
> 3. Never infer answers to [BLOCKING] steps — always call the tool or ask the user.

---

## Step 1: Read project context [BLOCKING]

**Action:** Check if `docs/codebase-summary.md` exists (use Glob or Read tool).

**Branch A — file exists:**
- Read `docs/codebase-summary.md`, `docs/code-standards.md`, `docs/system-architecture.md` in parallel
- Proceed to Step 2

**Branch B — file does NOT exist:**
- **[BLOCKING] Call `AskUserQuestion` NOW. Do NOT read any project files. Do NOT proceed to Step 2.**
  ```
  Header: "Project Docs"
  Question: "No docs/ found. How should I gather project context?"
  Options:
    - "Run /docs init first (Recommended)" — richer context, better config
    - "Scan files directly" — faster, less accurate for complex projects
  ```
- **If "Run /docs init first":** invoke `/docs init` skill, wait for completion, read `docs/*.md` → Step 2
- **If "Scan files directly":** read manifest files directly:
  - Check: `package.json`, `pyproject.toml`, `requirements.txt`, `go.mod`, `pom.xml`, `build.gradle`, `Gemfile`, `composer.json`, `Cargo.toml`, `Dockerfile`, `*.tf`
  - Also check: `tsconfig.json`, `.env`, `migrations/`, `generated/`
  - Proceed to Step 2

---

## Step 2: Classify archetype

Identify all matching archetypes (not just one). Multi-stack: list all stacks + frameworks explicitly (e.g. "Node/NestJS/TS + Python/FastAPI + Go/chi").

Use the Archetype Table (see `references/archetype-table.md`) to determine combined semgrep rulesets (additive across all stacks).

---

## Step 3: Suggest extra semgrep rulesets (optional)

**Note:** `generate-config.sh` always writes `p/auto` as the first ruleset (stack-aware, picks rules automatically).
Extra rulesets are purely additive — only needed for deeper coverage.

**Action:** Based on stack from Step 2, suggest relevant extras from `docs/semgrep-rulesets-catalog.md`
(e.g. `p/secrets`, `p/owasp-top-ten`, `p/jwt`). No blocking question — mention suggestion, let user confirm in Step 5.

---

## Step 4: Ask about optional gates [BLOCKING]

**Never silently skip SonarQube, DAST, or hooks.** Use `AskUserQuestion` with 3 questions in one call:

**Q1 — SonarQube:**
- Header: "SonarQube" | "Would you like to enable SonarQube quality gate?"
- "Yes, I have a server" → ask for `SONAR_HOST_URL` + `SONAR_TOKEN`, query profiles
- "No, skip for now" → disable gate in config

**Q2 — DAST (nuclei):**
- Header: "DAST scanning" | "Would you like to enable DAST (dynamic security testing with nuclei)?"
- "Yes, enable for CI" → ask for target URL, install nuclei
- "Yes, enable locally too" → set `dast.allow_local=true`, ask for target URL
- "No, skip" → disable gate in config

If DAST enabled, add 2 follow-up questions to the same call:

- **DAST Tags** — Header: "DAST scan scope"
  - "Broad (Recommended): owasp,sqli,xss,ssrf,rce,lfi,auth-bypass,exposure,misconfig,cve"
  - "Security-focused: owasp,sqli,xss,ssrf,rce,lfi,auth-bypass"
  - "Minimal: owasp,sqli,xss"
  - "Custom" → ask for comma-separated tags

- **DAST Blocking threshold** — Header: "DAST blocking threshold"
  - "Critical only" → `dast.block_severity: critical`
  - "Critical + High (Recommended)" → `dast.block_severity: high`
  - "Critical + High + Medium" → `dast.block_severity: medium`

**Q3 — Git hooks:**
- Header: "Git hooks" | "Install quality gates as git hooks?"
- "Yes, install hooks (Recommended)" → pass `--setup-hooks` to setup-all.sh
- "No, skip hooks" → do not pass `--setup-hooks`

**SonarQube profile query (if enabled):**
```bash
curl -s "$SONAR_HOST_URL/api/qualityprofiles/search?language=<lang>" \
     -H "Authorization: Bearer $SONAR_TOKEN"
# prefer "Sonar way Recommended" for API/backend; else "Sonar way"
```

**Credential persistence:**
- `sonar.host_url` → write to `.quality-gates/config.yaml` (non-sensitive)
- `SONAR_TOKEN` → append to `.env` (never write to config)
- Verify `.env` is in `.gitignore` — add it if missing

---

## Step 5: Confirm with user [BLOCKING]

Use `AskUserQuestion`:
- Show: `Detected: <stacks + frameworks>`
- Show: TypeScript: yes/no, ORM: yes/no, Template engine: yes/no
- Show: proposed semgrep rulesets, coverage threshold, scope dirs
- Show: sonar: enabled/disabled, dast: enabled/disabled, hooks: yes/no
- Options: `Apply this config` / `Customize` / `Use minimal defaults`

---

## Step 6: Generate config + persist credentials

```bash
bash .claude/skills/quality-gates/setup/generate-config.sh --non-interactive \
  --stacks=<stacks> \
  --semgrep-rulesets=<extra-rulesets-csv> \
  --coverage=<N> --scope=<dirs> \
  [--sonar-profile=<profile>] [--sonar-coverage-path=<path>] \
  [--sonar-coverage-exclusions=<paths>] [--sonar-cpd-exclusions=<paths>] \
  [--force]
```

After generating, persist credentials:
```
# Non-sensitive → .quality-gates/config.yaml
sonar.host_url, dast.endpoints_file, dast.allow_local, dast.block_severity, etc.

# Sensitive → append to .env (do not overwrite existing)
SONAR_TOKEN=<token>
```

Ensure `.quality-gates/reports/` exists: `mkdir -p .quality-gates/reports`

---

## Step 7: Setup + install validation

```bash
bash .claude/skills/quality-gates/setup/setup-all.sh --non-interactive --json \
  --stacks=<stacks> --coverage=<N> --file-max-loc=<N> \
  --gates=<gates> [--setup-semgrep] [--setup-dast] [--setup-hooks]
```

Parse JSON: `installed[]`, `missing[]`, `configured[]`, `skipped[]`.

---

## Step 8: Install guidance (per tool in missing[])

For each tool in `missing[]`:
1. Explain why the gate needs it
2. Use `AskUserQuestion`: "Install now / Disable gate / Install later"
   - **Install:** run install command, verify with `command -v <tool>`
   - **Disable:** re-run setup-all.sh with remaining gates
   - **Later:** note as pending
3. Re-run setup-all.sh to confirm final status

---

## Step 9: Summary

Print:
- Gates enabled and status
- Tools installed / missing
- Config files created
- `Run /quality-gates run to verify`
- Pending installs checklist (if any)
