# Split horizon

PowerDNS answers internal clients with private addresses; the public providers must answer the
Internet with public addresses, and must never publish a private one. dns-platform keeps a single
set of records and derives the public view during the public push.

```mermaid
flowchart LR
  R["www A 10.0.0.10<br/>db A 10.0.0.20<br/>app CNAME db"] --> PA[PublicAddresses]
  PA -->|"10.0.0.10 has a NAT entry"| W["www A 203.0.113.196"]
  PA -->|"10.0.0.20 has no entry"| X["db dropped"]
  X --> Y["app dropped<br/>(CNAME to a dropped name)"]
  W --> PUB[(Public provider)]
  R --> INT[(pdns-primary / pdns-serve<br/>private answers)]
```

## Processor `dns_platform.public_addresses.PublicAddresses`

For every A and AAAA record of the source zone:

1. a public value is kept;
2. a private value that has an entry in `addresses` is replaced by its public address;
3. any other private value is dropped;
4. duplicate values are merged, and a record left without values is dropped.

Then every CNAME or ALIAS in the same zone whose target has no records left is dropped, following
chains. Records in other zones that point to a dropped name are not checked.

| Option | Default | Meaning |
|---|---|---|
| `addresses` | `{}` | Map of private address to public address. Each key must be in a private range, each value outside them, and both of the same IP version; the job stops otherwise. |
| `private_ranges` | RFC 1918, `100.64.0.0/10`, `169.254.0.0/16`, `127.0.0.0/8`, `fc00::/7`, `fe80::/10` | What counts as private. Add internal ranges that are not private by RFC, for example a borrowed public range. |

```yaml
processors:
  public-addresses:
    class: dns_platform.public_addresses.PublicAddresses
    private_ranges: [10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 100.64.0.0/10,
                     169.254.0.0/16, 127.0.0.0/8, 'fc00::/7', 'fe80::/10']
    addresses:
      10.0.0.10: 203.0.113.196
  # safety net: drops any record that still has a private value (it does not fail the job, and
  # it also hides such records that already exist at the provider, so they are never deleted)
  private-reject:
    class: octodns.processor.filter.NetworkValueRejectlistFilter
    rejectlist: [10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 100.64.0.0/10,
                 169.254.0.0/16, 127.0.0.0/8, 'fc00::/7', 'fe80::/10']
zones:
  example.com.:
    sources: [admin, managed]
    processors: [public-addresses, private-reject]
    targets: [gcp]
```

Put `PublicAddresses` before the safety net, and use it only in the public job: the internal job
must copy private answers unchanged. The safety net filters silently; check the provider once
for private values left over from before the split horizon was configured, and delete them there.

## Names that exist only inside

A name whose addresses are all private and unmapped disappears from the public zone, together
with same-zone aliases to it. Internal clients still resolve it through `pdns-serve`. Use this to
keep internal hosts off the Internet without a second zone.

## Cloudflare proxy

For zones on Cloudflare, `dns_platform.cloudflare_proxy.ProxyAll` marks every A, AAAA, ALIAS and
CNAME record as proxied with automatic TTL. Run it after `PublicAddresses`, so that only public
records are proxied.
