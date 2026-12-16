# Container images

Both images are built for `linux/amd64` and `linux/arm64` by GitHub Actions and published to the
GitHub Container Registry with the release version as tag (for example `1.0.0`, plus `1.0`).
No `latest` tag is published: always name a version, and pin a digest in production.

## dns-platform-pdns

`ghcr.io/nobidev/dns-platform-pdns` is the upstream PowerDNS Authoritative Server image
(`powerdns/pdns-auth-51`, pinned by digest in `images/pdns/Dockerfile`) with three commands added
in `/usr/local/bin`. The server itself, its user and its entrypoint are unchanged.

| Command | Runs in | Environment |
|---|---|---|
| `dns-platform-server-init` | init container of `pdns-managed` and `pdns-primary` | `ZONES_FILE` (default `/etc/powerdns/server/zones`), `TSIG_NAME`, `TSIG_SECRET`, `NAMESERVERS`, `NS_TTL`, `DNSSEC`, `AXFR_TSIG` |
| `dns-platform-serve-init` | init container of `pdns-serve` | `PRIMARY_HOST`, `TSIG_SECRET`, `ZONES_FILE` (default `/etc/powerdns/serve/zones`) |
| `dns-platform-serve-ready` | readiness probe of `pdns-serve` | `ZONES_FILE`, `DNS_PORT` (default `5353`) |

`dns-platform-server-init` imports the TSIG key, creates each missing zone (SOA from
`default-soa-content`, plus the apex NS records), signs it when `DNSSEC=yes` and allows TSIG
transfers when `AXFR_TSIG=yes`. `dns-platform-serve-init` resolves the primary once and creates
each zone as a TSIG-authenticated secondary. `dns-platform-serve-ready` succeeds only when every
zone answers its SOA with NOERROR and the AA flag.

## dns-platform-octodns

`ghcr.io/nobidev/dns-platform-octodns` is a Python 3.13 slim image with a virtual environment in
`/opt/octodns` holding the pinned versions in `images/octodns/requirements.txt`:

- `octodns`
- `octodns-powerdns`
- `octodns-cloudflare`
- `octodns-googlecloud`

and the `dns_platform` package from `python/` (see [Configuration](configuration.md#extensions-in-the-image)).
It runs as UID 65532, with `HOME=/tmp` and the entrypoint `octodns-sync`.

```bash
docker run --rm ghcr.io/nobidev/dns-platform-octodns:1.0.0 --version
```

## Building locally

```bash
docker buildx build -t dns-platform-pdns:dev images/pdns
docker buildx build -t dns-platform-octodns:dev -f images/octodns/Dockerfile .
```

Base images are pinned by digest; update the digest and the version together.
