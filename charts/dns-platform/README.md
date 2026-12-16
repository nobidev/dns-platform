# dns-platform

An authoritative DNS platform for Kubernetes and OpenShift.

- `pdns`: primary PowerDNS (LMDB backend, HTTP API, TSIG-protected dynamic updates), StatefulSet.
- `pdns-serve`: secondary PowerDNS servers that serve client queries (Deployment, Service of type LoadBalancer).
- `poweradmin`: PowerAdmin web UI (SQLite on a PVC), optional Ingress.
- `octodns`, `octodns-arpa`: CronJobs that sync zones from `pdns` to public providers (Google Cloud DNS, Cloudflare) and generate PTR records.
- `external-dns`: ExternalDNS installed by Flux (`HelmRepository` and `HelmRelease`), plus static records as `DNSEndpoint` objects.

Object names are fixed (`pdns`, `pdns-api`, `pdns-serve`, `poweradmin`, `octodns`, `octodns-arpa`, `external-dns`);
everything is created in the release namespace. The chart adds no labels of its own and only one annotation (`helm.sh/resource-policy: keep`, see
`keepOnUninstall`), so objects that already exist with the same manifests can be adopted with
`helm upgrade --install --take-ownership` (see "Adopting existing objects").

## Prerequisites

Secrets are not created by the chart; create them in the release namespace first.

| Secret | Keys | Used by |
| --- | --- | --- |
| `pdns-api` (value `apiKeySecret`) | `api-key` | pdns, poweradmin, octodns, octodns-arpa, ExternalDNS |
| `pdns-serve-tsig` (value `pdnsServe.tsigSecret`) | `secret` | pdns-serve init container |
| `google-dns` (value `octodns.sync.googleSecret`) | `credentials.json` | octodns |
| `cloudflare-dns` (value `octodns.sync.cloudflareSecret`) | `api-token` | octodns |
| `poweradmin` (value `poweradmin.secret`) | `admin-password`, `session-key` | poweradmin |

The TLS Secret of the Ingress (`poweradmin.ingress.tlsSecretName`) is expected to be issued by cert-manager.

- The `DNSEndpoint` CRD (`externaldns.k8s.io/v1alpha1`) must exist before the chart is installed with a non-empty
  `dnsEndpoints`. It comes with the ExternalDNS chart, which this chart installs only through Flux, after Helm
  has finished. On a new cluster, install first with `dnsEndpoints: {}` and add the endpoints in a later upgrade.
- The Flux CRDs (`source.toolkit.fluxcd.io/v1` `HelmRepository`, `helm.toolkit.fluxcd.io/v2` `HelmRelease`) must
  exist when `externalDns.enabled` is true.

## Uninstalling

With `keepOnUninstall: true` (the default), `helm uninstall` keeps the Poweradmin database PVC and the ExternalDNS
`HelmRelease`. Everything else is deleted, including the `DNSEndpoint` objects. The kept `HelmRelease` then points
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
- The Secrets listed above.

## Values

| Value | Default | Description |
| --- | --- | --- |
| `images.pdns` | `docker.io/powerdns/pdns-auth-51:5.1.8` | PowerDNS Authoritative image (pdns, pdns-serve). Pin a digest. |
| `images.poweradmin` | `docker.io/poweradmin/poweradmin:4.5.1` | PowerAdmin image. |
| `images.octodns` | `docker.io/octodns/octodns:2026.12` | octoDNS image; must contain the providers used in the config. |
| `apiKeySecret` | `pdns-api` | Secret with the PowerDNS API key (key `api-key`). |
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
| `pdnsServe.zones` | `[]` | Zones served as secondary, one per item (file `zones` of the ConfigMap). |
| `pdnsServe.service.type` | `LoadBalancer` | Service type. |
| `pdnsServe.service.externalTrafficPolicy` | `Local` | External traffic policy. |
| `pdnsServe.service.annotations` | `{}` | Service annotations (for example MetalLB). |
| `pdnsServe.networkPolicy.enabled` | `true` | NetworkPolicy `pdns-serve` (DNS from anywhere). |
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
| `poweradmin.ingress.annotations` | `{}` | Ingress annotations (for example `cert-manager.io/cluster-issuer`). |
| `poweradmin.ingress.tlsSecretName` | `poweradmin-tls` | TLS Secret name. |
| `octodns.enabled` | `false` | Render ConfigMap `octodns` and the CronJobs. |
| `octodns.config` | `{}` | Extra files of ConfigMap `octodns`; provide `octodns.yaml` and, for the arpa job, `octodns-arpa.yaml`. The chart adds `subzones.py` (a PowerDNS provider that merges child zones into the parent) and `cloudflare_proxy.py` (a processor that proxies all records). |
| `octodns.sync.enabled` | `true` | Render CronJob `octodns`. |
| `octodns.sync.schedule`, `octodns.sync.suspend` | `*/2 * * * *`, `false` | Schedule and suspend flag. |
| `octodns.sync.googleSecret` | `google-dns` | Secret mounted at `/var/run/secrets/gcp`; empty omits the volume. |
| `octodns.sync.cloudflareSecret` | `cloudflare-dns` | Secret exported as `CLOUDFLARE_API_TOKEN`; empty omits it. |
| `octodns.arpa.enabled` | `false` | Render CronJob `octodns-arpa`. |
| `octodns.arpa.schedule`, `octodns.arpa.suspend` | `*/10 * * * *`, `false` | Schedule and suspend flag. |
| `octodns.resources` | see `values.yaml` | Resources of both jobs. |
| `dnsEndpoints` | `{}` | Map of DNSEndpoint name to its `spec.endpoints` list. Each key becomes one object. |
| `externalDns.enabled` | `false` | Render the Flux `HelmRepository` and `HelmRelease` `external-dns`. |
| `externalDns.repository.interval`, `.url` | `24h`, upstream chart repository | Flux source. |
| `externalDns.release.interval`, `.chartVersion` | `1h`, `1.24.0` | Flux release settings. |
| `externalDns.release.driftDetectionMode` | `""` | Flux drift detection mode of the HelmRelease (`enabled`, `warn` or `disabled`); empty leaves it unset. |
| `externalDns.release.values` | `{}` | Values of the external-dns chart, rendered as is. |
| `openshift.sccRoleBinding.enabled` | `false` | RoleBinding `system:openshift:scc:nonroot-v2`. |
| `openshift.sccRoleBinding.serviceAccount` | `external-dns` | Service account that receives the SCC. |
| `keepOnUninstall` | `true` | Annotate the Poweradmin PVC and the ExternalDNS `HelmRelease` with `helm.sh/resource-policy: keep`. |

Config file values (`pdns.config`, `octodns.config`) are inserted as data, so `{{ ... }}` inside them (for example the
Jinja template `api.conf.j2`) is not interpreted by Helm.

## Example

    helm upgrade --install dns-platform ./dns-platform -n dns-system -f my-values.yaml

## License

Copyright 2026 NobiDev. Licensed under the Apache License, Version 2.0; see `LICENSE` and
`NOTICE` at the root of the repository.
