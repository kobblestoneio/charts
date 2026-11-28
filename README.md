# Kobblestone Helm charts

Helm charts for [Kobblestone](https://kobblestone.io), the operator that runs Minecraft the Kubernetes way, and
[Obsidian](https://github.com/kobblestoneio/obsidian), its Minecraft router.

## Usage

```sh
helm repo add kobblestone https://kobblestoneio.github.io/charts
helm repo update
helm install kobblestone kobblestone/kobblestone --namespace kobblestone-system --create-namespace
helm install obsidian kobblestone/obsidian --namespace obsidian --create-namespace -f values.yaml
```

Charts are also published as OCI artifacts:

```sh
helm install kobblestone oci://ghcr.io/kobblestoneio/charts/kobblestone --namespace kobblestone-system --create-namespace
```

## Charts

| Chart | Description |
| --- | --- |
| [kobblestone](charts/kobblestone) | The Kobblestone operator and its CRDs. |
| [obsidian](charts/obsidian) | Obsidian, a hostname-based Minecraft router on HAProxy. |

## Development

```sh
helm lint charts/kobblestone --strict
helm template kobblestone charts/kobblestone -n kobblestone-system
helm lint charts/obsidian --strict -f charts/obsidian/ci/default-values.yaml
```

`ci/*-values.yaml` in a chart are the values chart-testing installs it with.

The kobblestone chart's CRDs and the operator's ClusterRole are not written by hand. They are copied from the operator repo's generated
manifests (`kustomize/generated`):

```sh
hack/sync-operator.sh ../kobblestone
```

### Releasing

1. kobblestone: sync the CRDs and RBAC from the operator release (see above). obsidian: the image
   `ghcr.io/kobblestoneio/obsidian:<appVersion>` must be published first, since CI installs the chart.
2. Bump `version` in the chart's `Chart.yaml`, and `appVersion` when it ships a new operator or Obsidian version.
3. Add an entry to [CHANGELOG.md](CHANGELOG.md) and merge to `main`. Merging alone publishes nothing.
4. Publish a GitHub release whose tag is `<chart>-<version>`, e.g. `kobblestone-0.1.0` or `obsidian-0.1.0`. The version must match the
   chart's `Chart.yaml`. The [release workflow](.github/workflows/release.yaml) then attaches the packaged chart to the
   release, adds it to the Helm repo index on the `gh-pages` branch and pushes it to `ghcr.io/kobblestoneio/charts`.

Pull requests that touch a chart are linted and installed into a kind cluster by the
[lint and test workflow](.github/workflows/lint-test.yaml). Chart changes require a version bump.

## License

[Apache 2.0](LICENSE)
