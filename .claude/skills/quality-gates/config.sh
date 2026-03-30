#!/usr/bin/env bash
# config.sh — quality-gates config management: validate + doctor subcommands.
# Usage: config.sh <validate|doctor>
# Exit codes: 0=ok, 1=errors found

SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE=".quality-gates/config.yaml"
CHECKS_DIR="$SKILL_DIR/checks"

# Source lib-gate-utils for print_status and env loading
# shellcheck source=checks/lib-gate-utils.sh
source "$CHECKS_DIR/lib-gate-utils.sh"

SUBCOMMAND="${1:-}"

# ── Helpers ───────────────────────────────────────────────────────────────────

_ok()   { printf '  ✅  %s\n' "$1"; }
_warn() { printf '  ⚠️   %s\n' "$1"; }
_err()  { printf '  ❌  %s\n' "$1"; }
_info() { printf '  ℹ️   %s\n' "$1"; }

# ── validate — parse + schema-check config.yaml ───────────────────────────────
cmd_validate() {
  local errors=0

  echo "🔎 Validating $CONFIG_FILE..."
  echo ""

  # 1. Config file must exist
  if [ ! -f "$CONFIG_FILE" ]; then
    _err "Config not found: $CONFIG_FILE"
    _info "Run: quality-gates setup"
    return 1
  fi
  _ok "Config file exists"

  # 2. YAML syntax check (yq if available)
  if command -v yq &>/dev/null; then
    if yq e '.' "$CONFIG_FILE" &>/dev/null 2>&1; then
      _ok "YAML syntax valid"
    else
      _err "YAML syntax error — run: yq e '.' $CONFIG_FILE"
      errors=$((errors + 1))
    fi
  else
    _info "yq not installed — skipping YAML syntax check"
  fi

  # 3. Required top-level keys
  for key in scope thresholds gates profiles; do
    if grep -qE "^${key}:" "$CONFIG_FILE" 2>/dev/null; then
      _ok "Required key present: $key"
    else
      _warn "Missing recommended key: $key (defaults will be used)"
    fi
  done

  # 4. Warn if sonar.token is non-empty
  local sonar_token
  sonar_token="$(read_config_value "sonar.token")"
  if [ -n "$sonar_token" ]; then
    _err "sonar.token is set in config — move it to SONAR_TOKEN env var or .env file"
    errors=$((errors + 1))
  fi

  # 5. Warn on unknown top-level keys (known set)
  local known_keys="scope gates thresholds trivy semgrep gitleaks nuclei sonar dast ignore profiles"
  while IFS= read -r line; do
    local tl_key
    tl_key="$(echo "$line" | sed 's/:.*//')"
    [ -z "$tl_key" ] && continue
    local found=false
    for k in $known_keys; do
      [ "$tl_key" = "$k" ] && found=true && break
    done
    if [ "$found" = "false" ]; then
      _warn "Unknown top-level key: '$tl_key'"
    fi
  done < <(grep -E '^[a-z]' "$CONFIG_FILE" 2>/dev/null | grep -v '^#')

  echo ""
  if [ "$errors" -gt 0 ]; then
    echo "Validation: $errors error(s) found"
    return 1
  else
    echo "Validation: OK"
    return 0
  fi
}

# ── doctor — full health check ────────────────────────────────────────────────
cmd_doctor() {
  local issues=0

  echo "🩺 Quality Gates — Doctor Report"
  echo ""

  # 1. Run validate first
  echo "── Config ────────────────────────────────────────"
  if cmd_validate; then
    _ok "Config valid"
  else
    issues=$((issues + 1))
  fi
  echo ""

  # 2. Check .env security
  echo "── .env Security ─────────────────────────────────"
  if [ -f ".env" ]; then
    _info ".env file found"
    if [ -f ".gitignore" ] && grep -q '\.env' ".gitignore" 2>/dev/null; then
      _ok ".env is in .gitignore"
    else
      _warn ".env is NOT in .gitignore — risk of committing secrets"
      issues=$((issues + 1))
    fi
  else
    _info "No .env file at project root"
  fi
  echo ""

  # 3. Tool availability per enabled gate
  echo "── Tools ─────────────────────────────────────────"
  _check_tool_doctor() {
    local gate="$1" tool="$2" hint="$3"
    local enabled
    enabled="$(read_config_value "gates.${gate}.enabled")"
    enabled="${enabled:-true}"
    if [ "$enabled" = "false" ]; then
      _info "$gate: disabled in config (skipping tool check)"
      return
    fi
    if command -v "$tool" &>/dev/null; then
      _ok "$gate: $tool installed ($(command -v "$tool"))"
    else
      _warn "$gate: $tool not installed → $hint"
      issues=$((issues + 1))
    fi
  }

  _check_tool_doctor secrets  gitleaks      "$(_os_install_hint gitleaks)"
  _check_tool_doctor deps     trivy         "$(_os_install_hint trivy)"
  _check_tool_doctor sast     semgrep       "$(_os_install_hint semgrep)"
  _check_tool_doctor dast     nuclei        "$(_os_install_hint nuclei)"
  _check_tool_doctor sonar    sonar-scanner "$(_os_install_hint sonar-scanner)"

  # Optional but helpful
  if command -v yq &>/dev/null; then
    _ok "yq installed — YAML parsing enabled"
  else
    _warn "yq not installed — using grep fallback for config reads ($(_os_install_hint yq))"
  fi
  if command -v jq &>/dev/null; then
    _ok "jq installed — JSON report parsing enabled"
  else
    _warn "jq not installed — report summaries may be unavailable"
  fi
  echo ""

  # 4. Env vars for enabled gates
  echo "── Environment Variables ─────────────────────────"
  local sonar_enabled
  sonar_enabled="$(read_config_value "gates.sonar.enabled")"
  sonar_enabled="${sonar_enabled:-false}"

  if [ "$sonar_enabled" = "true" ]; then
    if [ -n "${SONAR_HOST_URL:-}" ]; then
      _ok "SONAR_HOST_URL set"
    else
      _err "SONAR_HOST_URL not set (required when sonar gate is enabled)"
      issues=$((issues + 1))
    fi
    if [ -n "${SONAR_TOKEN:-}" ]; then
      _ok "SONAR_TOKEN set"
    else
      _err "SONAR_TOKEN not set (required when sonar gate is enabled)"
      issues=$((issues + 1))
    fi
    if [ -n "${SONAR_PROJECT_KEY:-}" ]; then
      _ok "SONAR_PROJECT_KEY set"
    else
      local cfg_key
      cfg_key="$(read_config_value "sonar.project_key")"
      if [ -n "$cfg_key" ]; then
        _ok "sonar.project_key set in config: $cfg_key"
      else
        _warn "SONAR_PROJECT_KEY not set and sonar.project_key empty"
      fi
    fi
  else
    _info "sonar gate disabled — skipping SonarQube env check"
  fi

  local dast_enabled
  dast_enabled="$(read_config_value "gates.dast.enabled")"
  dast_enabled="${dast_enabled:-false}"

  if [ "$dast_enabled" = "true" ]; then
    local endpoints_file
    endpoints_file="$(read_config_value "dast.endpoints_file")"
    endpoints_file="${endpoints_file:-.quality-gates/endpoints.txt}"
    if [ -f "$endpoints_file" ] && [ -s "$endpoints_file" ]; then
      _ok "DAST endpoints file exists: $endpoints_file"
    else
      _warn "DAST endpoints file missing or empty: $endpoints_file"
      issues=$((issues + 1))
    fi
    local allow_local base_url staging_url
    allow_local="${QUALITY_GATES_DAST_LOCAL:-$(read_config_value "dast.allow_local")}"
    base_url="${QUALITY_GATES_DAST_URL:-$(read_config_value "dast.base_url")}"
    staging_url="${QUALITY_GATES_STAGING_URL:-$(read_config_value "dast.staging_url")}"
    if [ "$allow_local" = "true" ] || [ "$allow_local" = "1" ]; then
      if [ -n "$base_url" ] || [ -n "$staging_url" ]; then
        _ok "DAST local enabled with target URL configured"
      else
        _warn "dast.allow_local=true but no base_url or staging_url set"
        issues=$((issues + 1))
      fi
    else
      _info "DAST runs in CI only (allow_local=false)"
    fi
  else
    _info "dast gate disabled — skipping DAST env check"
  fi
  echo ""

  # 5. Runtime env vars (informational)
  echo "── Runtime Env Vars ──────────────────────────────"
  if [ -n "${QUALITY_GATES_SCOPE:-}" ]; then
    _info "QUALITY_GATES_SCOPE=${QUALITY_GATES_SCOPE} (controls gitleaks scan mode: pre-commit|unset)"
  else
    _info "QUALITY_GATES_SCOPE not set (auto: diff-aware if BASE_SHA set, else full history)"
  fi
  if [ -n "${QUALITY_GATES_DAST_ENABLED:-}" ]; then
    _warn "QUALITY_GATES_DAST_ENABLED is set (deprecated — use dast.allow_local=true in config instead)"
  fi
  echo ""

  # 6. Available profiles
  echo "── Profiles ──────────────────────────────────────"
  if command -v yq &>/dev/null && [ -f "$CONFIG_FILE" ]; then
    local profiles
    profiles="$(yq e '.profiles | keys | .[]' "$CONFIG_FILE" 2>/dev/null)"
    if [ -n "$profiles" ]; then
      while IFS= read -r profile; do
        local gates
        gates="$(read_profile_gates "$profile")"
        _ok "Profile '$profile': $gates"
      done <<< "$profiles"
    else
      _info "No profiles defined in config"
    fi
  else
    _info "yq required to list profiles"
  fi
  echo ""

  # ── Summary
  echo "──────────────────────────────────────────────────"
  if [ "$issues" -gt 0 ]; then
    echo "Doctor: $issues issue(s) found — see warnings/errors above"
    return 1
  else
    echo "Doctor: All checks passed ✅"
    return 0
  fi
}

# ── Dispatch ──────────────────────────────────────────────────────────────────
case "$SUBCOMMAND" in
  validate) cmd_validate ;;
  doctor)   cmd_doctor ;;
  *)
    echo "Usage: quality-gates config <validate|doctor>"
    echo ""
    echo "  validate  Parse + schema-check .quality-gates/config.yaml"
    echo "  doctor    Full health check: config, tools, env vars, profiles"
    exit 1
    ;;
esac
