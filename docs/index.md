# dns-platform

dns-platform is an authoritative DNS platform for Kubernetes and OpenShift, packaged as one Helm
chart and two container images. It combines PowerDNS, PowerAdmin, ExternalDNS, cert-manager
DNS-01 and octoDNS so that one set of zones is served inside the cluster network and pushed to
public DNS providers (Google Cloud DNS or Cloudflare).

```mermaid
flowchart LR
  people([Operators]) -->|Poweradmin UI| admin[(pdns<br/>admin)]
  k8s([Ingress, Service,<br/>DNSEndpoint]) -->|ExternalDNS| managed[(pdns-managed)]
  cm([cert-manager<br/>DNS-01]) -->|RFC 2136| managed
  admin --> sync{{octoDNS<br/>CronJobs}}
  managed --> sync
  sync --> primary[(pdns-primary<br/>hidden, DNSSEC)]
  primary -->|AXFR + TSIG| serve[pdns-serve<br/>LoadBalancer]
  serve --> clients([Internal clients<br/>and resolvers])
  sync -->|public records only| public([Google Cloud DNS<br/>Cloudflare])
```

## Design principles

- **One writer per server.** People write the admin server through Poweradmin; ExternalDNS and
  cert-manager write `pdns-managed`; only octoDNS writes the hidden primary. No two writers race
  for the same records.
- **One served copy.** Clients query only `pdns-serve`, which transfers signed zones from the
  hidden primary. The writers are never exposed.
- **Split horizon.** The primary keeps private answers. Before each public push, a processor
  rewrites private addresses to their public (NAT) addresses and drops names that have none.
- **Everything in Git.** Zones, provider settings and NAT maps are Helm values; records that come
  from people live in the admin server, records that come from the cluster come from its objects.

## What is in the release

| Artifact | Where |
|---|---|
| Helm chart `dns-platform` | Helm repository `https://nobidev.github.io/dns-platform`, OCI `oci://ghcr.io/nobidev/charts/dns-platform`, GitHub Releases |
| Image `dns-platform-pdns` | `ghcr.io/nobidev/dns-platform-pdns` (PowerDNS Authoritative 5.1 with init and readiness commands) |
| Image `dns-platform-octodns` | `ghcr.io/nobidev/dns-platform-octodns` (octoDNS, providers and the `dns_platform` extensions) |
| Documentation | This site |

Chart, images and Git tag share one version number: chart `1.1.0` uses the images tagged `1.1.0`.

## Quick start

```bash
helm repo add dns-platform https://nobidev.github.io/dns-platform
helm repo update
helm upgrade --install dns-platform dns-platform/dns-platform \
  --version 1.1.0 --namespace dns-system --create-namespace -f my-values.yaml
```

Create the Secrets listed in [Installation](installation.md) first.

## License

Copyright 2026 NobiDev. Licensed under the Apache License, Version 2.0.
