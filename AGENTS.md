# Kobblestone Helm charts

Helm charts for the Kobblestone operator (`github.com/kobblestoneio/kobblestone`), in `charts/kobblestone`, and for
Obsidian (`github.com/kobblestoneio/obsidian`, a Minecraft router), in `charts/obsidian`. Changes are recorded in
`CHANGELOG.md`; CI (`.github/workflows`) runs chart-testing (`ct.yaml`) and releases.

## obsidian chart

- Obsidian is configured by flags only; `templates/deployment.yaml` builds them from values. Flag reference:
  `docs/configuration.md` in the obsidian repo. The API (`--api-binding`) is always on, since the probes use `/healthz`.
- The image runs as the `haproxy` user (uid 99) and needs writable `/run/obsidian` (emptyDir) for its generated config.
- `providers` is passed through as Obsidian's `--providers-config` (ConfigMap `<fullname>-providers`, with a checksum
  annotation so pods restart); `files` is a separate ConfigMap without checksum, since Obsidian reloads those files
  itself. `templates/rbac.yaml` derives Roles/ClusterRoles from the `kubernetes` and `kobblestone` providers.
- `ci/default-values.yaml` uses a `ClusterIP` Service: kind has no load balancer, and `ct install` waits for one.
  `ci/providers-values.yaml` covers providers (api, file from `files`, kubernetes with a ClusterRole); a `kobblestone`
  provider can't be tested in kind, which has no Kobblestone CRDs.
  CI pulls `ghcr.io/kobblestoneio/obsidian:<appVersion>`, so that image must be published before the chart PR.

## CRDs and RBAC (kobblestone chart)

- `files/crds/*.yaml` and `files/rbac/operator-role.yaml` are **not edited by hand**. Sync them from the operator release
  named by `appVersion` in `Chart.yaml`, with `hack/sync-operator.sh`. CI runs `hack/sync-operator.sh --check`.
  `OPERATOR_REF=<branch>` syncs from a branch while developing; never release a chart synced that way.
- CRDs are rendered as regular templates (`templates/crds.yaml`), not from `crds/`, so `helm upgrade` updates them.
  This also means `helm uninstall` **deletes** them, and with them every Kobblestone resource on the cluster, unless
  `crds.keep: true` (the default) added `helm.sh/resource-policy: keep`.

## Uninstalling on a cluster with real resources

Before `helm uninstall`, confirm that every CRD in `helm get manifest <release>` carries
`helm.sh/resource-policy: keep` (Helm checks the release manifest, not the live object). Then the uninstall only removes
the operator Deployment, Service, ServiceAccount and ClusterRole/Binding.

## Reinstalling after local operator development

Local operator runs and `kubectl apply` of the operator manifest take over fields of the CRDs. Installing the chart
afterwards then fails with `conflict with "kubectl-client-side-apply" ... .spec.versions`. Install with
`--take-ownership` (or force the server-side-apply conflicts), and check that the CRD versions match `appVersion`.
CRDs added by newer local builds (not in the chart) stay on the cluster.
