# dns-platform

An authoritative DNS platform for Kubernetes and OpenShift. Documentation:
<https://nobidev.github.io/dns-platform/>.

Every server has exactly one writer:

- `pdns` (admin): PowerDNS edited by people through Poweradmin (LMDB backend, HTTP API), StatefulSet.
- `pdns-managed`: PowerDNS written only by ExternalDNS and RFC 2136 updates (for example cert-manager DNS-01),
  StatefulSet. Its init container creates the zones, because ExternalDNS does not create zones.
- `pdns-primary`: hidden primary written only by octoDNS, optionally DNSSEC-signed, StatefulSet.
- `pdns-serve`: secondary PowerDNS servers that serve client queries and transfer their zones from
  `pdnsServe.primaryService` (Deployment, Service of type LoadBalancer).
- `poweradmin`: PowerAdmin web UI for `pdns` (SQLite on a PVC), optional Ingress.
- `octodns.jobs`: CronJobs that merge `pdns` and `pdns-managed` and push the result to `pdns-primary` and to public
  providers (Google Cloud DNS, Cloudflare), and generate PTR records.
- `external-dns`: ExternalDNS installed by Flux (`HelmRepository` and `HelmRelease`), plus static records as `DNSEndpoint` objects.
- `alerts`: PrometheusRule that alerts when an octoDNS job fails or a CronJob has not succeeded for a while.

Object names are fixed (`pdns`, `pdns-api`, `pdns-managed`, `pdns-managed-api`, `pdns-primary`, `pdns-primary-api`,
`pdns-serve`, `poweradmin`, `octodns`, `external-dns`, `dns-platform`), except the CronJobs, named after the keys of `octodns.jobs`;
everything is created in the release namespace. The chart adds no labels of its own and only the annotations
`helm.sh/resource-policy: keep` (see `keepOnUninstall`) and, with `reloader.enabled`, `secret.reloader.stakater.com/reload`, so objects that already exist with the same manifests can be adopted with
`helm upgrade --install --take-ownership` (see "Adopting existing objects").

## Prerequisites

Create these Secrets in the release namespace first, or let the chart generate them (see "Generated Secrets").

| Secret | Keys | Used by |
| --- | --- | --- |
| `pdns-api` (value `apiKeySecret`) | `api-key` | pdns, poweradmin, octoDNS jobs that read it |
| `pdns-managed-api` (value `pdnsManaged.apiKeySecret`) | `api-key` | pdns-managed, ExternalDNS, octoDNS jobs that read it |
| `pdns-primary-api` (value `pdnsPrimary.apiKeySecret`) | `api-key` | pdns-primary, octoDNS jobs that write it |
| `pdns-serve-tsig` (values `pdnsServe.tsigSecret`, `pdnsPrimary.tsig.secret`) | `secret` | pdns-serve and pdns-primary init containers |
| value `pdnsManaged.tsig.secret`, if set | `secret` | pdns-managed init container (RFC 2136 TSIG key) |
| each `secret` of `pdnsManaged.extraTsigKeys` and `pdnsPrimary.extraTsigKeys` | `secret` | init containers `tsig-extra-<index>` of that server |
| Secrets named in `octodns.jobs.*.env` and `.googleSecret` | as referenced | octoDNS jobs |
| `poweradmin` (value `poweradmin.secret`) | `admin-password`, `session-key` | poweradmin |

The TLS Secret of the Ingress (`poweradmin.ingress.tlsSecretName`) is expected to be issued by cert-manager.

- The `DNSEndpoint` CRD (`externaldns.k8s.io/v1alpha1`) must exist before the chart is installed with a non-empty
  `dnsEndpoints`. It comes with the ExternalDNS chart, which this chart installs only through Flux, after Helm
  has finished. On a new cluster, install first with `dnsEndpoints: {}` and add the endpoints in a later upgrade.
- The Flux CRDs (`source.toolkit.fluxcd.io/v1` `HelmRepository`, `helm.toolkit.fluxcd.io/v2` `HelmRelease`) must
  exist when `externalDns.enabled` is true.

## Generated Secrets

With `generatedSecrets.enabled: true` the chart renders, for each Secret of an enabled component in the table above
(not the octoDNS and TLS Secrets), an External Secrets Operator `Password` generator and an `ExternalSecret` of the
same name with `refreshPolicy: CreatedOnce`. ESO creates the Secret with random values (API keys: 48 letters and
digits; TSIG secrets: base64 of 32 letters and digits; Poweradmin: 32 letters and digits for each key) and does not
change it afterwards. The values never pass through Helm or Git.

- Requirements: ESO upstream v1.2.0 or later (or a vendor build of it): the `external-secrets.io/v1` API with
  `spec.refreshPolicy`, and a `generators.external-secrets.io/v1alpha1` `Password` generator with the fields
  `secretKeys` and `encoding`. Older versions drop these fields and write the single key `password`, which no
  reader expects. Check with `kubectl explain passwords.generators.external-secrets.io.spec`.
- A pre-created Secret of the same name is adopted by ESO, which replaces its values. Either delete it right
  before the upgrade that enables generation, then restart its readers, or list it in `generatedSecrets.exclude`
  to keep it pre-created.
- To rotate a generated Secret, delete it: ESO creates it again with new values. Restart its readers (or let
  Reloader do it, below). Do not edit a generated Secret: ESO notices the change and generates new values; to set
  a value of your own, list the Secret in `exclude` and manage it yourself.
- TSIG: `pdnsServe.tsigSecret` is imported at start by `pdns-serve` and, with `pdnsServe.primaryService:
  pdns-primary`, by `pdns-primary` (restart `pdns-primary` first). The admin server `pdns` imports no TSIG key: with
  `primaryService: pdns`, list `pdnsServe.tsigSecret` in `exclude` and manage the key in `pdns` yourself, or zone
  transfers to `pdns-serve` fail after generation.
- `poweradmin.secret`: Poweradmin creates its admin user with `admin-password` only when the user does not exist. On
  an existing installation, set the admin password in Poweradmin to the generated value once.
- Leaving generation for a Secret (adding it to `exclude`, or turning `generatedSecrets` off) removes its
  `ExternalSecret` from the release. With `keepOnUninstall: false` Helm deletes it, and Kubernetes then deletes the
  owned Secret: copy the Secret first, or delete the `ExternalSecret` yourself with `--cascade=orphan`. With
  `keepOnUninstall: true` the objects stay, no longer managed by Helm; delete them the same way.
- Secrets copied to other namespaces (for example the TSIG key of a cert-manager issuer) must reference the generated
  Secret, for example with an `ExternalSecret` of the `kubernetes` provider.

## Reloader

With `reloader.enabled: true` each Deployment and StatefulSet gets `secret.reloader.stakater.com/reload` with the
Secrets it reads, so that [Reloader](https://github.com/stakater/Reloader) restarts it when one of them changes.
Rotation by deleting a generated Secret creates a new Secret; Reloader reacts to that only when it runs with
`--reload-on-create=true` (the default is false). Under a GitOps controller that corrects drift, run Reloader with
`--reload-strategy=annotations`, as its README recommends. CronJobs read their Secrets at each run and need no restart. ExternalDNS is configured in
`externalDns.release.values`; add the annotation there if it reads a generated Secret.

## Uninstalling

With `keepOnUninstall: true` (the default), `helm uninstall` keeps the Poweradmin database PVC, the ExternalDNS
`HelmRelease` and, with `generatedSecrets.enabled`, the `Password` and `ExternalSecret` objects (so the generated
Secrets stay). Everything else is deleted, including the `DNSEndpoint` objects. The kept `HelmRelease` then points
to a deleted `HelmRepository`: ExternalDNS keeps running but is no longer reconciled until the chart is installed
again under the same release name, which adopts it. The annotation also stops Helm from deleting these two objects
on upgrade: with `externalDns.enabled: false` the `HelmRelease` must be deleted by hand. The PVC of the PowerDNS primary is a
StatefulSet claim and is never deleted by Helm. Deleting the `HelmRelease` uninstalls ExternalDNS, and deleting
the `DNSEndpoint` objects removes their records from PowerDNS.

## Adopting existing objects

Objects created with `kubectl apply` can be adopted with `helm upgrade --install --take-ownership`. Helm 4 uses
server-side apply by default; values that differ from the live objects then conflict with the field manager
`kubectl-client-side-apply`. Use `--server-side=false` to adopt with a client-side merge instead.

## Resources outside the chart

These are site specific and stay in a plain manifest:

- `Namespace` of the release.
- OpenShift `DNS` object `default` (`operator.openshift.io/v1`), if the cluster DNS operator must tolerate all nodes.
- MetalLB `IPAddressPool` and `BGPAdvertisement` for the address of `pdns-serve`; reference them with the annotations in
  `pdnsServe.service.annotations` (for example `metallb.io/address-pool`, `metallb.io/loadBalancerIPs`).
- The Secrets listed above, unless the chart generates them.

## Values

| Value | Default | Description |
| --- | --- | --- |
| `images.registry` | `ghcr.io/nobidev` | Registry of the default `pdns` and `octodns` images, `<registry>/dns-platform-<name>:<chart version>`. |
| `images.pdns` | `""` | PowerDNS image of all PowerDNS servers; empty = `dns-platform-pdns` of this chart version (PowerDNS Authoritative 5.1 with the init and readiness commands). An override must provide `dns-platform-server-init`, `dns-platform-serve-init` and `dns-platform-serve-ready`. Pin a digest. |
| `images.octodns` | `""` | octoDNS image of the jobs; empty = `dns-platform-octodns` of this chart version (octoDNS, the PowerDNS, Cloudflare and Google Cloud DNS providers and the `dns_platform` package). Pin a digest. |
| `images.poweradmin` | `docker.io/poweradmin/poweradmin:4.5.1` | PowerAdmin image. |
| `apiKeySecret` | `pdns-api` | Secret with the PowerDNS API key (key `api-key`). |
| `generatedSecrets.enabled` | `false` | Generate the Secrets of the enabled components with ESO (see "Generated Secrets"). |
| `generatedSecrets.exclude` | `[]` | Secret names that stay pre-created; each must be a Secret of an enabled component. |
| `reloader.enabled` | `false` | Annotate the Deployments and StatefulSets for Reloader (see "Reloader"). |
| `pdns.enabled` | `true` | Render ConfigMap, Services, StatefulSet and NetworkPolicy `pdns`. |
| `pdns.replicas` | `1` | StatefulSet replicas. |
| `pdns.affinity` | `{}` | Pod `affinity`, rendered as is. |
| `pdns.resources` | 50m/128Mi requests, 256Mi limit | Container resources. |
| `pdns.persistence.size` | `2Gi` | Size of the `data` volume claim template (immutable after creation). |
| `pdns.persistence.storageClassName` | `""` | Storage class; empty = cluster default. |
| `pdns.networkPolicy.enabled` | `true` | NetworkPolicy `pdns` (DNS from anywhere, API from the namespace). |
| `pdns.config` | see `values.yaml` | Files of ConfigMap `pdns`: `pdns.conf`, `api.conf.j2`, `dnsupdate-policy.lua`. The defaults are placeholders; restrict `webserver-allow-from` and `allow-dnsupdate-from` to the pod network and write your own update policy. |
| `pdnsServe.enabled` | `true` | Render ConfigMap, Deployment, Service and NetworkPolicy `pdns-serve`. |
| `pdnsServe.replicas` | `2` | Deployment replicas. |
| `pdnsServe.affinity` | pod anti-affinity per host | Pod `affinity`, merged with site values. |
| `pdnsServe.resources`, `pdnsServe.initResources` | see `values.yaml` | Resources of the server and of the `zones` init container. |
| `pdnsServe.tsigSecret` | `pdns-serve-tsig` | Secret with the TSIG secret (key `secret`). |
| `pdnsServe.primaryService` | `pdns` | Service the zones are transferred from (`pdns` or `pdns-primary`). |
| `pdnsServe.zones` | `[]` | Zones served as secondary, one per item (file `zones` of the ConfigMap). |
| `pdnsServe.service.type` | `LoadBalancer` | Service type. |
| `pdnsServe.service.externalTrafficPolicy` | `Local` | External traffic policy. |
| `pdnsServe.service.annotations` | `{}` | Service annotations (for example MetalLB). |
| `pdnsServe.networkPolicy.enabled` | `true` | NetworkPolicy `pdns-serve` (DNS from anywhere). |
| `pdnsManaged.enabled`, `pdnsPrimary.enabled` | `false` | Render ConfigMap, Services, StatefulSet and NetworkPolicy of the server. |
| `pdnsManaged.apiKeySecret`, `pdnsPrimary.apiKeySecret` | `pdns-managed-api`, `pdns-primary-api` | Secret with the server's own API key (key `api-key`). |
| `*.tsig.name`, `*.tsig.secret` | managed: empty; primary: `pdns-serve`, `pdns-serve-tsig` | TSIG key imported by the init container. |
| `*.extraTsigKeys` | `[]` | More TSIG keys, `{name, secret}` each (Secret key `secret`), imported by one init container each (`tsig-extra-<index>`). Restrict each key in the Lua update policy. Removing an item does not delete the key from the database: run `pdnsutil tsigkey delete <name>` in the server. |
| `*.dnssec` | managed: `false`; primary: `true` | Sign every listed zone that is not signed yet (`pdnsutil zone secure`). |
| `*.axfrTsig` | managed: `false`; primary: `true` | Allow zone transfers signed with the TSIG key. |
| `*.zones` | `[]` | Zones the init container creates (SOA from `default-soa-content`) when missing. |
| `*.nameservers`, `*.nsTtl` | `[]`, `3600` | Apex NS records (absolute names) added to a zone when the init container creates it. On the primary, use the names and TTL of the source zones, because octoDNS refuses a root NS change on an existing zone without `--force`; keep it empty on `pdns-managed`, so that a sync reading both servers does not see the apex NS twice. |
| `*.affinity`, `*.resources`, `*.initResources`, `*.persistence`, `*.networkPolicy.enabled` | see `values.yaml` | As for `pdns`. |
| `*.config` | see `values.yaml` | Files mounted under `/etc/powerdns/server`; `pdns.conf` is also `/etc/powerdns/pdns.conf`. On the primary, `default-soa-content` sets the SOA refresh, which is how often `pdns-serve` checks for changes (no NOTIFY, because pod addresses change). |
| `poweradmin.enabled` | `true` | Render PVC, Deployment, Service (and optional Ingress, NetworkPolicy). |
| `poweradmin.secret` | `poweradmin` | Secret with `admin-password` and `session-key`. |
| `poweradmin.applicationUrl` | `https://dns.example.com` | External URL (`PA_APPLICATION_URL`). |
| `poweradmin.dns.ns1`, `ns2`, `hostmaster`, `ttl` | example names, `300` | SOA/NS defaults for new zones. |
| `poweradmin.admin.username` | `admin` | Initial administrator. |
| `poweradmin.mfa.enabled`, `poweradmin.mfa.enforced` | `true`, `true` | Multi-factor authentication. |
| `poweradmin.lockoutEnabled` | `true` | Account lockout. |
| `poweradmin.resources` | see `values.yaml` | Container resources. |
| `poweradmin.persistence.size`, `.storageClassName` | `1Gi`, `""` | PVC `poweradmin-db`. |
| `poweradmin.networkPolicy.enabled` | `true` | Admit only the OpenShift router and host-network namespaces. Disable on other distributions. |
| `poweradmin.ingress.enabled` | `false` | Render the Ingress. |
| `poweradmin.ingress.host` | `dns.example.com` | Host of the Ingress and of its TLS entry. |
| `poweradmin.ingress.className` | `""` | `spec.ingressClassName`; empty leaves it unset. On OpenShift, use `openshift-default`. |
| `poweradmin.ingress.annotations` | `{}` | Ingress annotations (for example `cert-manager.io/cluster-issuer`). |
| `poweradmin.ingress.tlsSecretName` | `poweradmin-tls` | TLS Secret name. |
| `octodns.enabled` | `false` | Render ConfigMap `octodns` and the CronJobs. |
| `octodns.config` | `{}` | Files of ConfigMap `octodns`, mounted at `/etc/octodns` (also on `PYTHONPATH`): one octoDNS config per job. The image provides the source `dns_platform.subzones.PowerDnsWithSubzones` (a PowerDNS provider that merges child zones into the parent), the processor `dns_platform.cloudflare_proxy.ProxyAll` (proxies all records) and the processor `dns_platform.public_addresses.PublicAddresses` (split horizon for the public push; it replaces private A/AAAA values listed in its `addresses` map with public ones, drops other private values, records left empty and same-zone CNAME/ALIAS records that point to a dropped name; option `private_ranges` defaults to RFC 1918, 100.64.0.0/10, 169.254.0.0/16, 127.0.0.0/8, fc00::/7 and fe80::/10). |
| `octodns.jobs` | `{}` | CronJobs by name. Each runs `octodns-sync --doit` with `configFile`; keys `schedule`, `suspend`, `googleSecret` (mounted at `/var/run/secrets/gcp`) and `env` (list of `name`, `secret`, `key`). |
| `octodns.resources` | see `values.yaml` | Resources of every job. |
| `alerts.enabled`, `.labels` | `false`, `{}` | PrometheusRule `dns-platform` and its labels. |
| `alerts.failedWindowSeconds`, `.staleSeconds` | `900`, `900` | How long a failed job keeps `OctodnsSyncFailed` firing; age of the last success that fires `OctodnsSyncStale`, and how long a scheduled CronJob may go without any success before `OctodnsSyncNeverSucceeded`. |
| `dnsEndpoints` | `{}` | Map of DNSEndpoint name to its `spec.endpoints` list. Each key becomes one object. |
| `externalDns.enabled` | `false` | Render the Flux `HelmRepository` and `HelmRelease` `external-dns`. |
| `externalDns.repository.interval`, `.url` | `24h`, upstream chart repository | Flux source. |
| `externalDns.release.interval`, `.chartVersion` | `1h`, `1.24.0` | Flux release settings. |
| `externalDns.release.driftDetectionMode` | `""` | Flux drift detection mode of the HelmRelease (`enabled`, `warn` or `disabled`); empty leaves it unset. |
| `externalDns.release.values` | `{}` | Values of the external-dns chart, rendered as is. |
| `openshift.sccRoleBinding.enabled` | `false` | RoleBinding `system:openshift:scc:nonroot-v2`. |
| `openshift.sccRoleBinding.serviceAccount` | `external-dns` | Service account that receives the SCC. |
| `keepOnUninstall` | `true` | Annotate the Poweradmin PVC, the ExternalDNS `HelmRelease` and the generated `Password` and `ExternalSecret` objects with `helm.sh/resource-policy: keep`. |

Config file values (`pdns.config`, `octodns.config`) are inserted as data, so `{{ ... }}` inside them (for example the
Jinja template `api.conf.j2`) is not interpreted by Helm.

## Installing

From the Helm repository on GitHub Pages:

    helm repo add dns-platform https://nobidev.github.io/dns-platform
    helm upgrade --install dns-platform dns-platform/dns-platform --version 1.3.0 -n dns-system -f my-values.yaml

Or from the OCI registry:

    helm upgrade --install dns-platform oci://ghcr.io/nobidev/charts/dns-platform --version 1.3.0 -n dns-system -f my-values.yaml

## Upgrading from 0.x

- The scripts moved from the ConfigMaps into the `dns-platform-pdns` image, and the octoDNS extensions into the
  `dns-platform-octodns` image. `images.pdns` and `images.octodns` now default to these images; remove overrides
  that point to upstream images, or replace them with the new images pinned by digest.
- Rename the extension classes in your octoDNS configs: `subzones.PowerDnsWithSubzones` becomes
  `dns_platform.subzones.PowerDnsWithSubzones`, `cloudflare_proxy.ProxyAll` becomes
  `dns_platform.cloudflare_proxy.ProxyAll`, and `public_addresses.PublicAddresses` becomes
  `dns_platform.public_addresses.PublicAddresses`.
- `*.nsTtl` must be a positive integer; the init container stops otherwise.

## License

Copyright 2026 NobiDev. Licensed under the Apache License, Version 2.0; see `LICENSE` and
`NOTICE` at the root of the repository.
