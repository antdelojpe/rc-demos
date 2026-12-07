#!/usr/bin/env bash
# With the admission webhook installed, every Profile is checked against the
# extensions it declares. The valid Profile still gets in; the invalid ones are
# rejected with the reason.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"

require_commands kubectl
require_kind_context

log "CRD plus admission webhook"
expect_accepted "the committed request-logger Profile" "${VALID_PROFILE}"
expect_rejected "duplicate Condition names (still enforced by the CRD)" \
  "${PROFILES_DIR}/invalid-duplicate-names.yaml" \
  "condition names must be unique"
expect_rejected "unresolvable extension" \
  "${PROFILES_DIR}/invalid-extension.yaml" \
  "resolving extensions"
expect_rejected "unknown Condition kind" \
  "${PROFILES_DIR}/invalid-kind.yaml" \
  "texto que nao existe na mensagem"
expect_rejected "interface missing 'operations'" \
  "${PROFILES_DIR}/invalid-interface.yaml" \
  "Required property 'operations' is missing"
