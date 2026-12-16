# DNSSEC

## Signing inside the cluster

The init container of `pdns-primary` runs `pdnsutil zone secure` for every listed zone that is
not signed yet (`pdnsPrimary.dnssec: true`, the default). PowerDNS then signs the zone with its own
keys, stored in the primary's LMDB volume, and re-signs records as octoDNS changes them.
`pdns-serve` transfers the signed zones and serves the signatures unchanged; it holds no keys.

```mermaid
flowchart LR
  O[octoDNS] -->|unsigned records| P[(pdns-primary<br/>keys in LMDB)]
  P -->|signed zone<br/>AXFR + TSIG| S[pdns-serve]
  S -->|RRSIG, DNSKEY| C([Clients])
  O -->|records| G[(Google / Cloudflare<br/>signed with the provider's keys)]
  G -.->|DS at the registrar| REG([Parent zone])
```

Show the keys and the DS records of a zone:

```bash
kubectl -n dns-system exec pdns-primary-0 -c pdns -- pdnsutil zone show example.com
```

The keys live only in the primary's volume. Back up the volume, or export the keys with
`pdnsutil zone export-key <zone> <key id>` (PowerDNS 5.1 syntax); a new volume creates new
keys, and `pdnsutil zone export-ds <zone>` shows the DS records of the current ones.

## The public chain of trust

The public providers sign the zones they serve with their own keys, and the DS record at the
registrar points to those keys. The internal signatures therefore do not chain to the public DS.

!!! warning "Validating resolvers inside the network"
    A validating resolver that sends queries for a public zone to `pdns-serve` (for example
    through a forward zone) follows the public DS record, finds keys that do not match, and
    answers SERVFAIL. Either do not validate those forwarded zones (a negative trust anchor, or
    validation disabled per forward zone), or configure the internal keys as trust anchors on
    those resolvers. Zones that exist only inside (for example reverse zones of private ranges)
    have no public DS and are not affected.

To publish one signed copy everywhere instead, the providers must serve the zone signed with the
same keys (multi-signer DNSSEC, RFC 8901), which dns-platform does not configure.

## Turning it off

Set `pdnsPrimary.dnssec: false` to stop signing new zones. Zones that are already signed stay
signed; remove their keys with `pdnsutil zone dnssec-disable <zone>` on the primary.
