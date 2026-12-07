#!/usr/bin/env bash
# With only the CRD installed, Kubernetes enforces the schema and the CEL rules
# that ship inside it. Nothing resolves the extensions a Profile declares, so
# Profiles that are well formed but wrong against their extensions get in.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"

require_commands kubectl
require_kind_context

log "CRD only, no webhook"
expect_accepted "the committed request-logger Profile" "${VALID_PROFILE}"
expect_rejected "duplicate Condition names (CEL rule in the CRD)" \
  "${PROFILES_DIR}/invalid-duplicate-names.yaml" \
  "condition names must be unique"

log "These are well formed, so the CRD alone lets them through:"
expect_accepted "unresolvable extension (nothing checks it yet)" "${PROFILES_DIR}/invalid-extension.yaml"
expect_accepted "unknown Condition kind (nothing checks it yet)" "${PROFILES_DIR}/invalid-kind.yaml"
expect_accepted "interface missing 'operations' (nothing checks it yet)" "${PROFILES_DIR}/invalid-interface.yaml"
