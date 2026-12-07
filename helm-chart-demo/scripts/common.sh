#!/usr/bin/env bash
# Shared settings and helpers for the Helm chart demo. Sourced by the numbered
# scripts; not meant to be run directly.
# shellcheck disable=SC2034  # settings are used by the scripts that source this file

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "${DEMO_DIR}/.." && pwd)"

# The CRD chart is published to GHCR on every change to the CRD.
CRD_CHART="${CRD_CHART:-oci://ghcr.io/runtimeconditions/charts/runtime-conditions-crd}"
CRD_CHART_VERSION="${CRD_CHART_VERSION:-0.1.1}"

# The webhook needs a serving certificate, which cert-manager issues.
CERT_MANAGER_VERSION="${CERT_MANAGER_VERSION:-v1.16.2}"

# Where the admission webhook comes from:
#   git      build the image and use the chart from a pinned commit (default)
#   registry pull the chart and image published under ghcr.io/runtimeconditions
WEBHOOK_SOURCE="${WEBHOOK_SOURCE:-git}"
WEBHOOK_REPO="${WEBHOOK_REPO:-https://github.com/runtimeconditions/rc-admission-webhook.git}"
WEBHOOK_REF="${WEBHOOK_REF:-995a58b1f8e3a12565762ca076d8ed76ce8a53f8}"
WEBHOOK_CHART_REGISTRY="${WEBHOOK_CHART_REGISTRY:-oci://ghcr.io/runtimeconditions/charts/rc-admission-webhook}"
WEBHOOK_IMAGE="${WEBHOOK_IMAGE:-rc-admission-webhook:demo}"
WEBHOOK_NAMESPACE="${WEBHOOK_NAMESPACE:-rc-admission-webhook}"

# The webhook chart only admits traffic from namespaces labeled
# `webhook: enabled`, so the demo labels the namespace it applies Profiles in.
PROFILE_NAMESPACE="${PROFILE_NAMESPACE:-default}"

WORK_DIR="${DEMO_DIR}/.work"
VALID_PROFILE="${REPO_ROOT}/artifacts/request-logger-http.profile.yaml"
PROFILES_DIR="${DEMO_DIR}/profiles"

log() {
  printf '[helm-demo] %s\n' "$*"
}

fail() {
  printf '[helm-demo] ERROR: %s\n' "$*" >&2
  exit 1
}

require_commands() {
  local command
  for command in "$@"; do
    command -v "${command}" >/dev/null 2>&1 || fail "required command not found: ${command}"
  done
}

# The scripts install charts and label namespaces, so refuse to run against
# anything that is not a throwaway KinD cluster unless explicitly allowed.
require_kind_context() {
  local context
  context="$(kubectl config current-context 2>/dev/null)" || fail "no current kubectl context"
  if [[ "${context}" != kind-* && "${ALLOW_NON_KIND:-}" != "1" ]]; then
    fail "current kubectl context is '${context}', not a KinD cluster; set ALLOW_NON_KIND=1 to run anyway"
  fi
}

kind_cluster_name() {
  local context
  context="$(kubectl config current-context)"
  printf '%s' "${context#kind-}"
}

# Server-side dry run: runs the full admission chain (CRD schema, CEL rules and
# any validating webhook) without storing anything.
dry_run_create() {
  kubectl create --dry-run=server -f "$1" 2>&1
}

# A webhook that is down or not yet reachable also fails the request. That must
# never be mistaken for the webhook rejecting a Profile.
is_webhook_unavailable() {
  grep -qiE 'failed calling webhook|connection refused|no endpoints available|context deadline exceeded' <<<"$1"
}

# expect_accepted <description> <file>
expect_accepted() {
  local description="$1" file="$2" output
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    if output="$(dry_run_create "${file}")"; then
      log "PASS  accepted: ${description}"
      return 0
    fi
    if is_webhook_unavailable "${output}"; then
      sleep 3
      continue
    fi
    break
  done
  printf '%s\n' "${output}" >&2
  fail "expected the Profile to be accepted: ${description}"
}

# expect_rejected <description> <file> <text the rejection must contain>
expect_rejected() {
  local description="$1" file="$2" needle="$3" output
  if output="$(dry_run_create "${file}")"; then
    fail "expected the Profile to be rejected, but it was accepted: ${description}"
  fi
  if ! grep -qF -- "${needle}" <<<"${output}"; then
    printf '%s\n' "${output}" >&2
    fail "rejected, but not for the expected reason (wanted '${needle}'): ${description}"
  fi
  log "PASS  rejected: ${description}"
  log "      -> $(printf '%s' "${output}" | sed -E 's/^.*(denied the request: |is invalid: )//' | cut -c1-200)"
}
