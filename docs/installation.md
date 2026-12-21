# Installation

## Requirements

- Kubernetes 1.27 or later, or OpenShift 4.14 or later.
- A storage class for the PowerDNS and Poweradmin volumes.
- A load balancer implementation for the `pdns-serve` Service (for example MetalLB).
- For `externalDns.enabled`: Flux source and helm controllers.
- For `alerts.enabled`: the Prometheus Operator CRDs and kube-state-metrics.
- For DNS-01: cert-manager with an RFC 2136 issuer that points to `pdns-managed`.

## 1. Namespace and Secrets

Create these Secrets in the release namespace first, or set `generatedSecrets.enabled: true` so that the
External Secrets Operator generates them (see the chart README, "Generated Secrets"); the provider
credentials of the octoDNS jobs are always created by hand:

| Secret | Keys | Used by |
|---|---|---|
| `pdns-api` | `api-key` | pdns (admin), Poweradmin, octoDNS |
| `pdns-managed-api` | `api-key` | pdns-managed, ExternalDNS, octoDNS |
| `pdns-primary-api` | `api-key` | pdns-primary, octoDNS |
| `pdns-serve-tsig` | `secret` (base64 HMAC-SHA256) | pdns-primary and pdns-serve (zone transfers) |
| TSIG Secret named in `pdnsManaged.tsig.secret` | `secret` | pdns-managed (RFC 2136 updates) |
| `poweradmin` | `admin-password`, `session-key` | Poweradmin |
| Provider credentials named in `octodns.jobs.*` | as referenced | octoDNS |

```bash
kubectl create namespace dns-system
for s in pdns-api pdns-managed-api pdns-primary-api; do
  kubectl -n dns-system create secret generic "$s" --from-literal=api-key="$(openssl rand -hex 32)"
done
kubectl -n dns-system create secret generic pdns-serve-tsig \
  --from-literal=secret="$(openssl rand -base64 32)"
kubectl -n dns-system create secret generic poweradmin \
  --from-literal=admin-password="$(openssl rand -base64 24)" \
  --from-literal=session-key="$(openssl rand -hex 32)"
```

## 2. Values

Start from a small values file and grow it; [Configuration](configuration.md) explains each part.

```yaml
pdnsManaged:
  enabled: true
  zones: [k8s.example.com]
pdnsPrimary:
  enabled: true
  nameservers: [ns1.example.com., ns2.example.com.]
  zones: [example.com, k8s.example.com]
pdnsServe:
  primaryService: pdns-primary
  zones: [example.com, k8s.example.com]
  service:
    annotations:
      metallb.io/loadBalancerIPs: 192.0.2.53
poweradmin:
  applicationUrl: https://dns.example.com
  ingress:
    enabled: true
    host: dns.example.com
octodns:
  enabled: true
  config: {}   # see Configuration
  jobs: {}
```

## 3. Install

```bash
helm repo add dns-platform https://nobidev.github.io/dns-platform
helm repo update
helm upgrade --install dns-platform dns-platform/dns-platform \
  --version 1.1.0 -n dns-system -f my-values.yaml
```

The same chart is available as an OCI artifact:

```bash
helm upgrade --install dns-platform oci://ghcr.io/nobidev/charts/dns-platform \
  --version 1.1.0 -n dns-system -f my-values.yaml
```

On a new cluster, install first with `dnsEndpoints: {}`: the `DNSEndpoint` CRD comes with
ExternalDNS, which Flux installs after Helm has finished.

## 4. Check

```bash
kubectl -n dns-system get pods,cronjobs
dig @192.0.2.53 example.com SOA +dnssec
```

`pdns-serve` pods become ready only when every listed zone answers its SOA authoritatively.

## Adopting existing objects

Objects created with `kubectl apply` can be adopted with `helm upgrade --install
--take-ownership`. Helm 4 uses server-side apply by default; values that differ from the live
objects then conflict with the field manager `kubectl-client-side-apply`. Use
`--server-side=false` to adopt with a client-side merge instead.

## Uninstalling

With `keepOnUninstall: true` (the default), `helm uninstall` keeps the Poweradmin database PVC
and the ExternalDNS `HelmRelease`; the PowerDNS volumes are StatefulSet claims and are never
deleted by Helm. Deleting the `HelmRelease` uninstalls ExternalDNS, and deleting the
`DNSEndpoint` objects removes their records from PowerDNS.
