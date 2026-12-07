#!/usr/bin/env bash
# Install cert-manager and the RuntimeConditionsProfile admission webhook.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"

require_commands kubectl helm
require_kind_context
cd "${DEMO_DIR}"

log "installing cert-manager ${CERT_MANAGER_VERSION}"
helm upgrade --install cert-manager cert-manager \
  --repo https://charts.jetstack.io --version "${CERT_MANAGER_VERSION}" \
  --namespace cert-manager --create-namespace \
  --set crds.enabled=true --wait --timeout 5m

webhook_args=()
case "${WEBHOOK_SOURCE}" in
  git)
    require_commands git docker kind
    log "building the webhook from ${WEBHOOK_REPO} at ${WEBHOOK_REF}"
    src="${WORK_DIR}/rc-admission-webhook"
    if [[ ! -d "${src}/.git" ]]; then
      mkdir -p "${src}"
      git -C "${src}" init --quiet
      git -C "${src}" remote add origin "${WEBHOOK_REPO}"
    fi
    git -C "${src}" fetch --quiet --depth 1 origin "${WEBHOOK_REF}"
    git -C "${src}" checkout --quiet --force FETCH_HEAD
    docker build --quiet --tag "${WEBHOOK_IMAGE}" "${src}"
    kind load docker-image "${WEBHOOK_IMAGE}" --name "$(kind_cluster_name)"
    chart=".work/rc-admission-webhook/charts/rc-admission-webhook"
    helm dependency update "${chart}" >/dev/null
    webhook_args=(
      --set "image.repository=${WEBHOOK_IMAGE%%:*}"
      --set "image.tag=${WEBHOOK_IMAGE##*:}"
      --set image.pullPolicy=Never
    )
    ;;
  registry)
    chart="${WEBHOOK_CHART_REGISTRY}"
    ;;
  *)
    fail "WEBHOOK_SOURCE must be 'git' or 'registry', got '${WEBHOOK_SOURCE}'"
    ;;
esac

log "installing the webhook chart (cert-manager is already running, so it is not a dependency here)"
helm upgrade --install rc-admission-webhook "${chart}" \
  --namespace "${WEBHOOK_NAMESPACE}" --create-namespace \
  --set certManager.installDependency=false \
  ${webhook_args[@]+"${webhook_args[@]}"} \
  --wait --timeout 5m

kubectl label namespace "${PROFILE_NAMESPACE}" webhook=enabled --overwrite
kubectl --namespace "${WEBHOOK_NAMESPACE}" wait --for=condition=Ready \
  --timeout=120s certificate --all

log "webhook installed:"
kubectl --namespace "${WEBHOOK_NAMESPACE}" get pods
