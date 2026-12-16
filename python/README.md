# dns-platform octoDNS extensions

Python package `dns_platform`, installed in the `ghcr.io/nobidev/dns-platform-octodns` image.

| Class | Kind | Purpose |
|---|---|---|
| `dns_platform.public_addresses.PublicAddresses` | processor | Split horizon: rewrites private A/AAAA values to their public (NAT) addresses and drops the rest before a public push |
| `dns_platform.cloudflare_proxy.ProxyAll` | processor | Marks every A, AAAA, ALIAS and CNAME record as proxied with automatic TTL for Cloudflare |
| `dns_platform.subzones.PowerDnsWithSubzones` | source | PowerDNS source that folds child zones into their parent zone |

See the documentation at <https://nobidev.github.io/dns-platform/>.

## Tests

```bash
python3 -m venv .venv && .venv/bin/pip install -e '.[test]' && .venv/bin/pytest
```
