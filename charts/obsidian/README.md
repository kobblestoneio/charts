# Obsidian Helm chart

Installs [Obsidian](https://github.com/kobblestoneio/obsidian), a Minecraft router: players connect to one address, and
Obsidian sends each one to the right server based on the hostname they connected with. Player traffic is handled by
HAProxy; routes come from the chart's values and can be changed at runtime through a REST API.

> [!NOTE]
> Obsidian is in early development (v0.x). Flags and the REST API may still change between minor versions.

## Install

```yaml
# values.yaml
routes:
  srv1.example.com: srv1.minecraft.svc.cluster.local:25565
  srv2.example.com: srv2.minecraft.svc.cluster.local:25565
defaultRoute: srv3.minecraft.svc.cluster.local:25565
```

```sh
helm repo add kobblestone https://kobblestoneio.github.io/charts
helm repo update
helm install obsidian kobblestone/obsidian --namespace obsidian --create-namespace -f values.yaml
```

Or straight from the OCI registry:

```sh
helm install obsidian oci://ghcr.io/kobblestoneio/charts/obsidian --namespace obsidian --create-namespace -f values.yaml
```

The players' Service is a `LoadBalancer` on port 25565 by default. Point your hostnames' DNS records at its external
address.

Backends are `host[:port]`. Use fully qualified Service names (`<service>.<namespace>.svc.cluster.local`): Obsidian
does not apply DNS search domains.

## Routes

Routes in `routes` and `defaultRoute` are passed to Obsidian at startup, so changing them with `helm upgrade` rolls the
pod: the new pod starts first, then the old one gives its connected players `shutdownTimeout` (30s) before closing their
connections.

To change routes without a restart, use the REST API on the `<release>-api` Service:

```sh
kubectl -n obsidian port-forward deploy/obsidian-obsidian 8080
curl -X PUT localhost:8080/api/v1/routes/srv3.example.com -d '{"backend": "srv3.minecraft.svc.cluster.local:25565"}'
```

Routes added through the API are kept in memory only: after a restart, a pod starts from the values again. With more than
one replica, an API call reaches only one of the pods, so use more than one replica only with routes from values or
[providers](#providers).

## Providers

[Providers](https://github.com/kobblestoneio/obsidian/blob/main/docs/providers.md) let Obsidian take routes from where
they live: a file, a URL, annotated Kubernetes Services, or Kobblestone `Route`s. Every replica reads the same routes,
and they survive restarts. List them in `providers`, in priority order (the first one claiming a hostname wins):

```yaml
providers:
  - type: api                  # keeps routes, defaultRoute, webhooks and the REST API working
  - name: gitops
    type: file
    file:
      path: /etc/obsidian/files/routes.json
  - name: public
    type: kubernetes
    kubernetes:
      instance: public
      namespaces: [minecraft]
files:
  routes.json:
    routes:
      srv1.example.com: srv1.minecraft.svc.cluster.local:25565
```

- `providers` becomes Obsidian's providers config. Changing it rolls the pods, since Obsidian reads it at startup.
- `files` holds the documents for `file` providers, mounted at `/etc/obsidian/files/<name>`. Changing them does **not**
  restart the pods: Obsidian picks the change up once the kubelet has updated the mounted ConfigMap, usually within a
  minute or two.
- With `rbac.create` (the default), the chart creates what the providers need to read the Kubernetes API: for a
  `kubernetes` provider a Role on Services in each of its `namespaces`, or a ClusterRole without them, and for a
  `kobblestone` provider a Role on `routes.kobblestone.io` in its namespace (default: the release's). The service
  account token is mounted automatically for both.
- `routes`, `defaultRoute` and `webhooks` belong to the `api` provider. Without `{type: api}` in `providers`, the chart
  refuses to render them, and the REST API is read-only.

With a `kobblestone` provider, Obsidian routes the `Route`s of a Kobblestone `Router`:

```yaml
providers:
  - type: kobblestone
    kobblestone:
      router: my-router
```

Install the release in the Router's namespace, or set `kobblestone.namespace`. Note that the servers Kobblestone runs
only accept connections from Kobblestone's own Routers, Networks and Bots, so this Obsidian can read the Routes but
players can't reach those servers through it.

## Sleep, wake and offline MOTD

[Route options](https://github.com/kobblestoneio/obsidian/blob/main/docs/sleep.md) can stop idle servers and start
them when a player joins, through webhooks you receive, and show a server list text while a server is down. Routes
with options come from providers, e.g. a file from `files`:

```yaml
providers:
  - type: api
  - name: gitops
    type: file
    file:
      path: /etc/obsidian/files/routes.json
files:
  routes.json:
    routes:
      srv1.example.com:
        backend: srv1.minecraft.svc.cluster.local:25565
        sleep: {after: 15m}          # sends route.idle after 15 minutes without players
        wake: {hold: 30s}            # sends route.wake and holds joining players until the server answers
      srv2.example.com:
        backend: srv2.minecraft.svc.cluster.local:25565
        offline_motd: "srv2: back after maintenance"
offlineMotd: "Offline, check back later"   # for routes without their own text
webhooks:
  - id: sleep
    url: https://receiver.example.com/obsidian
    events: [route.idle, route.wake]
```

`route.idle` and `route.wake` exist only in the `obsidian` format (the default) and must be listed in `events`.

## Autoscaling

`autoscaling.enabled: true` creates a HorizontalPodAutoscaler (`autoscaling/v2`) between `minReplicas` and
`maxReplicas`, scaling on CPU (`targetCPUUtilizationPercentage`, 80% of `resources.requests.cpu` by default), memory
or your own `metrics`. It needs the metrics server in the cluster. As with several replicas, take routes from values:
pods the autoscaler adds start without routes added through the API.

Each pod removed by a scale-down disconnects its players after `shutdownTimeout`. The default `behavior` therefore
removes at most one pod per 5 minutes.

## mc-router compatibility

Obsidian also serves mc-router's REST API, so tools written for mc-router can manage it (`api.mcRouterCompat`).

## Securing the API

Whoever can use the API decides which server players are sent to. The `<release>-api` Service is `ClusterIP` and should
never be exposed to the internet. On top of that:

- `api.auth.enabled: true` requires a bearer token for the API and `/metrics`. The chart creates a Secret
  `<release>-api-token` with a random token and keeps it across upgrades, or uses `api.auth.existingSecret`.
- `networkPolicy.enabled: true` opens the Minecraft port to everyone and the API port only to the peers in
  `networkPolicy.apiFrom`. With an empty `apiFrom`, nothing but the kubelet's probes reaches the API.

## Real player addresses

By default, Kubernetes may send players' connections through another node first, and Obsidian sees that node's address
instead of the player's. To keep the real address, for logs, `--clients-to-allow`/`--clients-to-deny` and the servers,
either:

- set `service.externalTrafficPolicy: Local`, or
- have your load balancer send the PROXY protocol and set `proxyProtocol.receive: true` (and `trustedProxies`).

With `proxyProtocol.send: true`, Obsidian passes the address on to the servers. They have to accept the PROXY protocol
then (on Paper: `proxies.proxy-protocol: true`).

## Webhooks and metrics

`webhooks` creates webhooks at startup, for player connections and route changes. They are stored in a Secret, since
headers often hold credentials; `webhooksExistingSecret` uses your own Secret with a `webhooks.json` key instead. See
[webhooks](https://github.com/kobblestoneio/obsidian/blob/main/docs/webhooks.md).

Prometheus metrics are at `/metrics` on the API port. `metrics.serviceMonitor.enabled: true` creates a ServiceMonitor
for the Prometheus Operator, with the API token when `api.auth.enabled` is on.

## Other options

Every [Obsidian flag](https://github.com/kobblestoneio/obsidian/blob/main/docs/configuration.md) not covered by a value
can be passed through `extraArgs`, e.g. `--connection-rate-limit=50`. HAProxy uses one worker thread per CPU of the
container's limit (`resources.limits.cpu`, rounded up).

See [values.yaml](values.yaml) for all values.

## Using Obsidian with Kobblestone

The [Kobblestone](https://kobblestone.io) operator runs its own routers (`Router` resources) and does not need this
chart. Use the chart to run Obsidian on its own, in front of any Minecraft servers.
