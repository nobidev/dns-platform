# Architecture

## Components

```mermaid
flowchart TB
  subgraph ns[Release namespace]
    direction TB
    subgraph writers[Writers]
      pa[Deployment poweradmin<br/>PowerAdmin, SQLite PVC]
      admin[StatefulSet pdns<br/>admin server, LMDB]
      managed[StatefulSet pdns-managed<br/>LMDB]
      ed[HelmRelease external-dns<br/>installed by Flux]
    end
    subgraph sync[Synchronisation]
      oi[CronJob octodns-internal]
      op[CronJob octodns-public]
      oa[CronJob octodns-arpa]
    end
    primary[StatefulSet pdns-primary<br/>hidden primary, DNSSEC, LMDB]
    serve[Deployment pdns-serve<br/>secondaries, 2+ replicas]
    svc[Service pdns-serve<br/>type LoadBalancer, UDP/TCP 53]
    rule[PrometheusRule dns-platform]
  end
  pa -->|HTTP API| admin
  ed -->|HTTP API| managed
  cm[cert-manager] -->|RFC 2136 + TSIG| managed
  admin --> oi
  managed --> oi
  oi -->|HTTP API| primary
  admin --> oa
  managed --> oa
  oa -->|PTR records| primary
  admin --> op
  managed --> op
  op --> google[Google Cloud DNS]
  op --> cf[Cloudflare]
  primary -->|AXFR + TSIG| serve
  serve --- svc
  svc --> clients([Clients and resolvers])
```

The CronJob names come from the keys of `octodns.jobs`; the three above are the typical set.

| Component | Kind | Written by | Read by | Exposed |
|---|---|---|---|---|
| `pdns` (admin) | StatefulSet, LMDB volume | Poweradmin (HTTP API) | octoDNS | Services `pdns`, `pdns-api` inside the cluster |
| `pdns-managed` | StatefulSet, LMDB volume | ExternalDNS (HTTP API), cert-manager (RFC 2136) | octoDNS | Services `pdns-managed`, `pdns-managed-api` inside the cluster |
| `pdns-primary` | StatefulSet, LMDB volume | octoDNS only | `pdns-serve` (AXFR) | Services `pdns-primary`, `pdns-primary-api` inside the cluster |
| `pdns-serve` | Deployment, LMDB in `emptyDir` | zone transfers | clients | Service `pdns-serve` (LoadBalancer) |
| `poweradmin` | Deployment, SQLite PVC | operators | - | Service, optional Ingress |
| octoDNS jobs | CronJobs | - | admin and managed (sources) | - |
| `external-dns` | Flux HelmRepository + HelmRelease | - | Kubernetes API | - |

## Why three PowerDNS servers

A zone written by several tools at once loses changes: ExternalDNS deletes records it believes it
owns, octoDNS replaces whole record sets, and people edit by hand. dns-platform gives each writer
its own server:

- **Admin** holds the records that people maintain.
- **Managed** holds records that the cluster derives from its own objects (ExternalDNS with a TXT
  registry) and short-lived ACME challenge records (cert-manager). Its init container creates the
  zones, because ExternalDNS never creates zones.
- **Primary** holds the merged result. octoDNS is its only writer, so a sync either applies a
  complete plan or nothing. It signs the zones (DNSSEC) and allows TSIG-signed transfers only.

Every octoDNS job reads the two sources, admin and managed: `octodns-internal` writes the merged
zones to the primary, `octodns-public` pushes them to the public providers and `octodns-arpa`
writes the derived PTR records to the reverse zones of the primary. A failure of one job never
stops the others.

`pdns-serve` replicas start empty, create every zone as a secondary of the primary and become
ready only when each zone answers its SOA authoritatively. They poll the primary at the SOA
refresh interval; NOTIFY is not used, because pod addresses change.

## Network policy

Each PowerDNS server admits DNS (port 5353) from anywhere and its HTTP API (port 8081) only from
pods of the release namespace. Poweradmin admits only the OpenShift router and host-network
namespaces; disable `poweradmin.networkPolicy.enabled` on other distributions and write your own.

## Security context

Every container runs as non-root with a read-only root file system, no privilege escalation, all
capabilities dropped and the `RuntimeDefault` seccomp profile. The `dns-platform-octodns` image
runs as UID 65532; on OpenShift the restricted SCC assigns its own UID.
