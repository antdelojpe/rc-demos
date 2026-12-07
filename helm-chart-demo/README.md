# Helm chart demo: the CRD, with and without the admission webhook

**Install the `RuntimeConditionsProfile` CRD from its Helm chart, then show what the
admission webhook adds on top of it.**

The platform engineer's automation story starts with installing the Runtime Conditions
pieces on a cluster. This demo proves that path end to end on a throwaway
[KinD](https://kind.sigs.k8s.io/) cluster, and checks the behavior at each stage with
server-side dry runs, so nothing is ever stored.

```text
helm install runtime-conditions-crd        (published chart, pinned version)
        |
        v
CRD only: schema + CEL rules
  valid Profile ........................... accepted
  duplicate Condition names ............... rejected by the CRD
  unresolvable extension / unknown kind /
  incomplete interface .................... accepted (nothing checks them yet)
        |
        v
helm install cert-manager + rc-admission-webhook
        |
        v
CRD + webhook: Conditions checked against the extensions the Profile declares
  valid Profile ........................... accepted
  duplicate Condition names ............... rejected by the CRD
  unresolvable extension .................. rejected by the webhook
  unknown kind ............................ rejected by the webhook
  incomplete interface .................... rejected by the webhook
```

## Prerequisites

`docker`, [`kind`](https://kind.sigs.k8s.io/docs/user/quick-start/),
[`kubectl`](https://kubernetes.io/docs/tasks/tools/), [`helm`](https://helm.sh/docs/intro/install/)
and, for the default webhook source, `git`. The demo needs internet access: the CRD chart
comes from GHCR, and the webhook downloads the extension definitions a Profile declares.

## Run it

```sh
helm-chart-demo/scripts/run-demo.sh
```

This creates a KinD cluster named `rc-helm-demo`, runs the four steps below, and deletes the
cluster when it finishes. Set `KEEP_CLUSTER=1` to keep it, or `KIND_CLUSTER=<name>` to
reuse a cluster you already have.

The numbered scripts can also be run one at a time against the current `kubectl` context.
They refuse to run unless it is a KinD context (`kind-*`); set `ALLOW_NON_KIND=1` to
override that.

| Script | What it does |
| --- | --- |
| [`01-install-crd.sh`](scripts/01-install-crd.sh) | Installs the CRD chart from `oci://ghcr.io/runtimeconditions/charts/runtime-conditions-crd` |
| [`02-test-without-webhook.sh`](scripts/02-test-without-webhook.sh) | Dry-runs the valid Profile and the invalid ones with only the CRD installed |
| [`03-install-webhook.sh`](scripts/03-install-webhook.sh) | Installs cert-manager, then the admission webhook chart, and labels the namespace |
| [`04-test-with-webhook.sh`](scripts/04-test-with-webhook.sh) | Dry-runs the same Profiles again and expects the invalid ones to be rejected |

## The Profiles

The valid Profile is the committed
[`artifacts/request-logger-http.profile.yaml`](../artifacts/request-logger-http.profile.yaml).
The invalid ones live in [`profiles/`](profiles/):

| File | Why it is invalid | Rejected by |
| --- | --- | --- |
| [`invalid-duplicate-names.yaml`](profiles/invalid-duplicate-names.yaml) | Two Conditions share a name | The CRD (CEL rule) |
| [`invalid-extension.yaml`](profiles/invalid-extension.yaml) | The declared extension cannot be resolved | The webhook |
| [`invalid-kind.yaml`](profiles/invalid-kind.yaml) | The Condition kind is not defined by the declared extension | The webhook |
| [`invalid-interface.yaml`](profiles/invalid-interface.yaml) | An `http` interface without the required `operations` | The webhook |

A rejection only counts if the message says the webhook (or the CRD rule) denied the
Profile. A webhook that is down also fails the request, because the chart uses
`failurePolicy: Fail`; the scripts treat that as an error, not as a rejection.

## Where the webhook comes from

By default (`WEBHOOK_SOURCE=git`) the demo builds the webhook image and uses its chart
from a pinned commit of
[`rc-admission-webhook`](https://github.com/runtimeconditions/rc-admission-webhook),
because the webhook chart and image are not pulled anonymously from GHCR today. This needs
`git`, `docker` and `kind`. Once they are public, run the demo against the published
artifacts instead:

```sh
WEBHOOK_SOURCE=registry helm-chart-demo/scripts/run-demo.sh
```

## Settings

| Variable | Default | Meaning |
| --- | --- | --- |
| `CRD_CHART_VERSION` | `0.1.1` | Version of the CRD chart to install |
| `CERT_MANAGER_VERSION` | `v1.16.2` | cert-manager chart version |
| `WEBHOOK_SOURCE` | `git` | `git` builds from `WEBHOOK_REF`; `registry` pulls the published chart and image |
| `WEBHOOK_REF` | pinned commit | Commit of `rc-admission-webhook` to build, for `WEBHOOK_SOURCE=git` |
| `PROFILE_NAMESPACE` | `default` | Namespace labeled `webhook: enabled`, which the chart's NetworkPolicy requires |
| `KIND_CLUSTER` | `rc-helm-demo` | KinD cluster name used by `run-demo.sh` |
| `KEEP_CLUSTER` | unset | Set to `1` to keep the cluster `run-demo.sh` created |

## CI

[`helm-chart-demo.yaml`](../.github/workflows/helm-chart-demo.yaml) runs `run-demo.sh` on
every change to this demo or to the committed Profile.

## Clean up

`run-demo.sh` deletes the cluster it created. To remove a kept one:

```sh
kind delete cluster --name rc-helm-demo
```

The webhook checkout and build inputs are cached under `helm-chart-demo/.work/`, which is
git-ignored.
