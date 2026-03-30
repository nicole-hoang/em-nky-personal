#!/usr/bin/env bash
# generate-config.sh — Write .quality-gates/config.yaml from Claude-provided flags.
# Claude (reasoning layer) provides all flags; this script writes deterministically.
# Usage: generate-config.sh [flags]
# POSIX/bash 3.2 compatible (macOS default shell)

SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$SKILL_DIR/checks/lib-gate-utils.sh"

# ── Defaults ──────────────────────────────────────────────────────────────────
STACKS=""
SEMGREP_RULESETS=""
COVERAGE=80
FILE_MAX_LOC=200
SCOPE_INCLUDE="src/"
SCOPE_EXCLUDE=""
GATES="secrets,sast,deps,coverage,file-size"
SONAR_COVERAGE_PATH=""
SONAR_SOURCES="src/"
SONAR_PROFILE=""
SONAR_COVERAGE_EXCLUSIONS=""
SONAR_CPD_EXCLUSIONS=""
FORCE=false
DRY_RUN=false
NON_INTERACTIVE=false

# ── Flag parsing ───────────────────────────────────────────────────────────────
while [ $# -gt 0 ]; do
  case "$1" in
    --non-interactive)             NON_INTERACTIVE=true; shift ;;
    --force)                       FORCE=true; shift ;;
    --dry-run)                     DRY_RUN=true; shift ;;
    --stacks=*)                    STACKS="${1#--stacks=}"; shift ;;
    --semgrep-rulesets=*)          SEMGREP_RULESETS="${1#--semgrep-rulesets=}"; shift ;;
    --coverage=*)                  COVERAGE="${1#--coverage=}"; shift ;;
    --file-max-loc=*)              FILE_MAX_LOC="${1#--file-max-loc=}"; shift ;;
    --scope=*)                     SCOPE_INCLUDE="${1#--scope=}"; shift ;;
    --gates=*)                     GATES="${1#--gates=}"; shift ;;
    --sonar-coverage-path=*)       SONAR_COVERAGE_PATH="${1#--sonar-coverage-path=}"; shift ;;
    --sonar-sources=*)             SONAR_SOURCES="${1#--sonar-sources=}"; shift ;;
    --sonar-profile=*)             SONAR_PROFILE="${1#--sonar-profile=}"; shift ;;
    --sonar-coverage-exclusions=*) SONAR_COVERAGE_EXCLUSIONS="${1#--sonar-coverage-exclusions=}"; shift ;;
    --sonar-cpd-exclusions=*)      SONAR_CPD_EXCLUSIONS="${1#--sonar-cpd-exclusions=}"; shift ;;
    *)                             shift ;;
  esac
done

# ── Sanitize numeric values (strip non-numeric chars) ─────────────────────────
COVERAGE="${COVERAGE//[^0-9]/}"
FILE_MAX_LOC="${FILE_MAX_LOC//[^0-9]/}"
[ -z "$COVERAGE" ]     && COVERAGE=80
[ -z "$FILE_MAX_LOC" ] && FILE_MAX_LOC=200

# p/auto is always included as the base ruleset — detects stack and picks rules.
# User can add extra rulesets via --semgrep-rulesets (e.g. p/secrets,p/owasp-top-ten).
if [ -z "$SEMGREP_RULESETS" ]; then
  SEMGREP_RULESETS="p/auto"
else
  # Prepend p/auto if not already present
  echo "$SEMGREP_RULESETS" | grep -qE '(^|,)p/auto(,|$)' || SEMGREP_RULESETS="p/auto,${SEMGREP_RULESETS}"
fi

# ── Build YAML sections ────────────────────────────────────────────────────────

# scope.include — from comma-separated SCOPE_INCLUDE
build_include_yaml() {
  local yaml=""
  local IFS_SAVE="$IFS"
  IFS=','
  for d in $SCOPE_INCLUDE; do
    d="$(echo "$d" | tr -d ' ')"
    [ -n "$d" ] && yaml="${yaml}    - ${d}"$'\n'
  done
  IFS="$IFS_SAVE"
  echo "$yaml"
}

# scope.exclude — always add sensible defaults + user extras
build_exclude_yaml() {
  local yaml=""
  if [ -n "$SCOPE_EXCLUDE" ]; then
    local IFS_SAVE="$IFS"
    IFS=','
    for p in $SCOPE_EXCLUDE; do
      p="$(echo "$p" | tr -d ' ')"
      [ -n "$p" ] && yaml="${yaml}    - \"${p}\""$'\n'
    done
    IFS="$IFS_SAVE"
  fi
  yaml="${yaml}"'    - "**/node_modules/**"'$'\n'
  yaml="${yaml}"'    - "**/dist/**"'$'\n'
  yaml="${yaml}"'    - "**/__pycache__/**"'$'\n'
  yaml="${yaml}"'    - "**/*.test.*"'$'\n'
  yaml="${yaml}"'    - "**/migrations/**"'$'\n'
  echo "$yaml"
}

# semgrep rulesets as YAML list
build_semgrep_rulesets_yaml() {
  local yaml=""
  local IFS_SAVE="$IFS"
  IFS=','
  for r in $SEMGREP_RULESETS; do
    r="$(echo "$r" | tr -d ' ')"
    [ -n "$r" ] && yaml="${yaml}  - ${r}"$'\n'
  done
  IFS="$IFS_SAVE"
  echo "$yaml"
}

# Gate enabled/disabled block based on GATES flag
build_gates_yaml() {
  local enabled_gates="$GATES"
  local all_gates="secrets deps sast dast coverage file-size sonar"
  local yaml=""
  for gate in $all_gates; do
    # Check if gate name (or dash-normalized) appears in enabled list
    if echo "$enabled_gates" | grep -qE "(^|,)${gate}(,|$)"; then
      yaml="${yaml}  ${gate}:"$'\n'
      yaml="${yaml}    enabled: true"$'\n'
    else
      yaml="${yaml}  ${gate}:"$'\n'
      yaml="${yaml}    enabled: false"$'\n'
    fi
  done
  echo "$yaml"
}

# SonarQube section (only if coverage path or profile set)
build_sonar_yaml() {
  local yaml=""
  [ -z "$SONAR_COVERAGE_PATH" ] && [ -z "$SONAR_PROFILE" ] && return 0

  yaml="sonar:"$'\n'
  [ -n "$SONAR_SOURCES" ]    && yaml="${yaml}  sources: ${SONAR_SOURCES}"$'\n'
  [ -n "$SONAR_COVERAGE_PATH" ] && yaml="${yaml}  coverage_path: ${SONAR_COVERAGE_PATH}"$'\n'
  [ -n "$SONAR_PROFILE" ]    && yaml="${yaml}  quality_profile: \"${SONAR_PROFILE}\""$'\n'

  if [ -n "$SONAR_COVERAGE_EXCLUSIONS" ]; then
    yaml="${yaml}  coverage_exclusions:"$'\n'
    local IFS_SAVE="$IFS"
    IFS=','
    for e in $SONAR_COVERAGE_EXCLUSIONS; do
      e="$(echo "$e" | tr -d ' ')"
      [ -n "$e" ] && yaml="${yaml}    - \"${e}\""$'\n'
    done
    IFS="$IFS_SAVE"
  fi

  if [ -n "$SONAR_CPD_EXCLUSIONS" ]; then
    yaml="${yaml}  cpd_exclusions:"$'\n'
    local IFS_SAVE="$IFS"
    IFS=','
    for e in $SONAR_CPD_EXCLUSIONS; do
      e="$(echo "$e" | tr -d ' ')"
      [ -n "$e" ] && yaml="${yaml}    - \"${e}\""$'\n'
    done
    IFS="$IFS_SAVE"
  fi

  echo "$yaml"
}

# ── Assemble config YAML ───────────────────────────────────────────────────────
INCLUDE_YAML="$(build_include_yaml)"
EXCLUDE_YAML="$(build_exclude_yaml)"
RULESETS_YAML="$(build_semgrep_rulesets_yaml)"
GATES_YAML="$(build_gates_yaml)"
SONAR_YAML="$(build_sonar_yaml)"

GENERATED_YAML="# ADF Quality Gates — project config
# Generated by /quality-gates setup
# Stacks: ${STACKS:-unknown}

scope:
  include:
${INCLUDE_YAML}  exclude:
${EXCLUDE_YAML}
thresholds:
  coverage: ${COVERAGE}
  file_max_loc: ${FILE_MAX_LOC}

trivy:
  severity: CRITICAL,HIGH
  ignore_unfixed: true

semgrep:
  severity: ERROR
  changed_files_only: true
  rulesets:
${RULESETS_YAML}
dast:
  tags: owasp,sqli,xss
  block_severity: high

gates:
${GATES_YAML}
${SONAR_YAML}"

# ── Output ─────────────────────────────────────────────────────────────────────
QG_DIR=".quality-gates"
CONFIG_FILE="$QG_DIR/config.yaml"

if [ "$DRY_RUN" = "true" ]; then
  echo "# --- DRY RUN (not written) ---"
  echo "$GENERATED_YAML"
  exit 0
fi

if [ -f "$CONFIG_FILE" ] && [ "$FORCE" != "true" ]; then
  print_status "setup" "skip" "$CONFIG_FILE already exists (use --force to override)"
  exit 0
fi

mkdir -p "$QG_DIR"
printf '%s\n' "$GENERATED_YAML" > "$CONFIG_FILE"
print_status "setup" "ok" "created $CONFIG_FILE"
