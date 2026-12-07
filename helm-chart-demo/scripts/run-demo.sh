#!/usr/bin/env bash
# Run the whole demo on a throwaway KinD cluster: install the CRD chart, test
# Profiles without the webhook, install the webhook, test them again.
#
#   KIND_CLUSTER   cluster name (default: rc-helm-demo)
#   KEEP_CLUSTER=1 keep the cluster this script created, for poking around
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"

require_commands kind kubectl helm

KIND_CLUSTER="${KIND_CLUSTER:-rc-helm-demo}"
created=0

if grep -qx "${KIND_CLUSTER}" <<<"$(kind get clusters)"; then
  log "reusing KinD cluster ${KIND_CLUSTER}"
  kubectl config use-context "kind-${KIND_CLUSTER}" >/dev/null
else
  log "creating KinD cluster ${KIND_CLUSTER}"
  kind create cluster --name "${KIND_CLUSTER}" --wait 120s
  created=1
fi

cleanup() {
  if [[ "${created}" == "1" && "${KEEP_CLUSTER:-}" != "1" ]]; then
    log "deleting KinD cluster ${KIND_CLUSTER} (KEEP_CLUSTER=1 keeps it)"
    kind delete cluster --name "${KIND_CLUSTER}" >/dev/null
  fi
}
trap cleanup EXIT

"${SCRIPT_DIR}/01-install-crd.sh"
"${SCRIPT_DIR}/02-test-without-webhook.sh"
"${SCRIPT_DIR}/03-install-webhook.sh"
"${SCRIPT_DIR}/04-test-with-webhook.sh"

log "demo finished: the CRD chart installs with and without the webhook, and the webhook rejects invalid Profiles"
