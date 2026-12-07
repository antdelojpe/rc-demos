#!/usr/bin/env bash
# Install the RuntimeConditionsProfile CRD from its published Helm chart.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"

require_commands kubectl helm
require_kind_context
cd "${DEMO_DIR}"

log "installing ${CRD_CHART} version ${CRD_CHART_VERSION}"
helm upgrade --install rc-crd "${CRD_CHART}" --version "${CRD_CHART_VERSION}"

kubectl wait --for=condition=Established --timeout=60s \
  crd/runtimeconditionsprofiles.runtimeconditions.io

log "CRD installed:"
kubectl get crd runtimeconditionsprofiles.runtimeconditions.io
