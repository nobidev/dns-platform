# Configuration

The full list of values, with defaults, is in the
[chart README](https://github.com/nobidev/dns-platform/blob/main/charts/dns-platform/README.md)
and in `values.yaml`. This page explains how the parts fit together.

## Images

| Value | Default |
|---|---|
| `images.registry` | `ghcr.io/nobidev` |
| `images.pdns` | empty: `<registry>/dns-platform-pdns:<chart version>` |
| `images.octodns` | empty: `<registry>/dns-platform-octodns:<chart version>` |
| `images.poweradmin` | `docker.io/poweradmin/poweradmin:4.5.1` |

Pin a digest in production, for example
`images.pdns: ghcr.io/nobidev/dns-platform-pdns:1.0.0@sha256:...`. A mirror only needs
`images.registry`.

## Zones

Each zone is listed where it lives:

| Value | Purpose |
|---|---|
| `pdnsManaged.zones` | Zones that ExternalDNS and cert-manager write. Created empty (SOA only). |
| `pdnsPrimary.zones` | Every zone that clients query, including reverse zones. Created with the apex NS records in `pdnsPrimary.nameservers`. |
| `pdnsServe.zones` | The zones `pdns-serve` transfers; normally the same list as the primary. |

Admin zones are created through Poweradmin. The init containers create missing zones at pod
start and never delete one; a change of the lists changes the ConfigMap checksum, which restarts
the pods. Delete a zone that is no longer needed with `pdnsutil zone delete <zone>` on the server
that holds it, after removing it from the octoDNS configs.

Use exactly the apex NS names and TTL of the source zones in `pdnsPrimary.nameservers` and
`nsTtl`: octoDNS refuses a change of the root NS on an existing zone without `--force`.

## Primary and SOA refresh

`pdns-serve` checks the primary at the SOA refresh interval, set with `default-soa-content` in
`pdnsPrimary.config."pdns.conf"`, for example `ns1.example.com. hostmaster.example.com. 0 60 60
604800 300` (refresh 60 s). Set `pdnsServe.primaryService: pdns-primary`; the default `pdns`
transfers directly from the admin server (a setup without octoDNS).

## octoDNS jobs

`octodns.config` holds one octoDNS configuration file per job; `octodns.jobs` creates one CronJob
per key:

```yaml
octodns:
  enabled: true
  config:
    octodns-internal.yaml: |
      manager:
        max_workers: 1
      providers:
        admin:
          class: octodns_powerdns.PowerDnsProvider
          host: pdns-api.dns-system.svc
          api_key: env/PDNS_ADMIN_API_KEY
        managed:
          class: octodns_powerdns.PowerDnsProvider
          host: pdns-managed-api.dns-system.svc
          api_key: env/PDNS_MANAGED_API_KEY
        primary:
          class: octodns_powerdns.PowerDnsProvider
          host: pdns-primary-api.dns-system.svc
          api_key: env/PDNS_PRIMARY_API_KEY
      processors:
        extdns-owner:
          class: octodns.processor.filter.NameRejectlistFilter
          rejectlist: ['/^_extdns([.-]|$)/']
      zones:
        example.com.:
          sources: [admin, managed]
          processors: [extdns-owner]
          targets: [primary]
  jobs:
    octodns-internal:
      configFile: octodns-internal.yaml
      schedule: "*/2 * * * *"
      env:
      - {name: PDNS_ADMIN_API_KEY, secret: pdns-api, key: api-key}
      - {name: PDNS_MANAGED_API_KEY, secret: pdns-managed-api, key: api-key}
      - {name: PDNS_PRIMARY_API_KEY, secret: pdns-primary-api, key: api-key}
```

Each job runs `octodns-sync --doit` with its file. Job keys:

| Key | Meaning |
|---|---|
| `configFile` | File name in `octodns.config` (required). |
| `schedule`, `suspend` | CronJob schedule and suspension. A run never overlaps the previous run of the same job (`concurrencyPolicy: Forbid`), is not retried (`backoffLimit: 0`) and is stopped after 10 minutes. |
| `env` | Environment variables from Secrets (`name`, `secret`, `key`), referenced as `env/<name>` in the config. |
| `googleSecret` | Secret with `credentials.json`, mounted at `/var/run/secrets/gcp`. |

### Extensions in the image

| Class | Use |
|---|---|
| `dns_platform.subzones.PowerDnsWithSubzones` | Source. Like `PowerDnsProvider`, plus option `subzones` (map of parent zone to child zones): records of the children are added to the parent, without the child apex NS. Use it for public pushes, where the provider holds only the parent zone. |
| `dns_platform.public_addresses.PublicAddresses` | Processor. Split horizon; see [Split horizon](split-horizon.md). |
| `dns_platform.cloudflare_proxy.ProxyAll` | Processor. Proxies every A, AAAA, ALIAS and CNAME record on Cloudflare. |

`/etc/octodns` is on `PYTHONPATH`, so a site-specific processor can still be shipped as a `.py`
file in `octodns.config`.

## ExternalDNS

With `externalDns.enabled`, the chart creates a Flux `HelmRepository` and `HelmRelease` for the
upstream ExternalDNS chart; `externalDns.release.values` is passed as is. Point it at
`pdns-managed-api`, use the TXT registry with a prefix (for example `--txt-prefix=_extdns.`) and
filter that prefix out of the octoDNS jobs, as above. Static records go in `dnsEndpoints`, one
`DNSEndpoint` object per key.

## cert-manager DNS-01

Give `pdns-managed` a TSIG key (`pdnsManaged.tsig.name`, `.secret`) and a Lua update policy in its
`pdns.conf` that allows that key to change `_acme-challenge` records only. Configure an RFC 2136
solver with `nameserver` set to the `pdns-managed` Service.

For RFC 2136 clients outside the cluster, such as hypervisors that request their own
certificates, add a separate key in `pdnsManaged.extraTsigKeys` and allow it in the Lua policy only
for the names those clients own. Expose `pdns-managed` to them with a Service of your own (for
example a LoadBalancer with `externalTrafficPolicy: Local`), and check the client address in the
policy where the client addresses are known.

cert-manager uses its recursive name servers both to find the zone of a challenge record and to
check propagation. Publicly, child zones are folded into their parent, so public resolvers alone
would make cert-manager send the update for `example.com` instead of `k8s.example.com`, which
`pdns-managed` refuses. List the `pdns-serve` address first and public resolvers after it, for
example `--dns01-recursive-nameservers-only --dns01-recursive-nameservers=192.0.2.53:53,1.1.1.1:53,8.8.8.8:53`,
and serve every zone that cert-manager writes from `pdns-serve` (`pdnsServe.zones`).

## Alerts

`alerts.enabled` creates PrometheusRule `dns-platform`; see [Operations](operations.md).
