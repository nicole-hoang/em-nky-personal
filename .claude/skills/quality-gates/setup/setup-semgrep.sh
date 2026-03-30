#!/usr/bin/env bash
# setup-semgrep.sh — Hint for adding custom semgrep rules.
# Custom rules are loaded by adding '.semgrep' to semgrep.rulesets in config.yaml.
# check-sast.sh will then pass --config .semgrep on top of --config auto.

SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$SKILL_DIR/checks/lib-gate-utils.sh"

print_status "semgrep" "info" "To add custom rules, create .semgrep/ with your rule YAML files"
print_status "semgrep" "info" "Then add '.semgrep' to semgrep.rulesets in .quality-gates/config.yaml"
echo ""
echo "Example .semgrep/custom-rules.yaml:"
echo "  rules:"
echo "    - id: my-custom-rule"
echo "      pattern: ..."
echo "      message: ..."
echo "      languages: [javascript]"
echo "      severity: ERROR"
