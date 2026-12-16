# Data flows

## A record from a Kubernetes object

```mermaid
sequenceDiagram
  autonumber
  participant K as Kubernetes API
  participant E as ExternalDNS
  participant M as pdns-managed
  participant I as octodns-internal
  participant P as pdns-primary
  participant S as pdns-serve
  participant C as Client
  K->>E: Ingress / Service / DNSEndpoint changed
  E->>M: PATCH zone (record + TXT registry record)
  Note over I: every 2 minutes
  I->>M: read zones
  I->>I: merge with the admin server, drop the ExternalDNS registry records, plan
  I->>P: apply plan (HTTP API)
  P->>P: re-sign changed records (DNSSEC)
  Note over S: at the SOA refresh interval
  S->>P: SOA check, then AXFR with TSIG
  C->>S: query
  S-->>C: signed answer
```

## A record edited by an operator

```mermaid
sequenceDiagram
  autonumber
  participant U as Operator
  participant W as Poweradmin
  participant A as pdns (admin)
  participant I as octodns-internal
  participant P as pdns-primary
  U->>W: edit record
  W->>A: HTTP API
  I->>A: read zone
  I->>P: apply plan
```

The same name and type must not exist in both admin and managed: octoDNS stops the sync with a
duplicate record error, and the alert `OctodnsSyncFailed` fires.

## A certificate issued with DNS-01

```mermaid
sequenceDiagram
  autonumber
  participant CM as cert-manager
  participant M as pdns-managed
  participant O as octodns-public
  participant G as Public provider
  participant LE as ACME CA
  CM->>M: RFC 2136 UPDATE _acme-challenge TXT (TSIG)
  Note over O: next run (every 2 minutes)
  O->>M: read the zone (child zones folded into the parent)
  O->>G: push the TXT record
  CM->>CM: wait until public resolvers see the record
  LE->>G: resolve _acme-challenge
  CM->>M: RFC 2136 delete
```

cert-manager checks propagation on public resolvers, because the challenge is validated through
the public delegation.

## The public push

```mermaid
flowchart LR
  A[(pdns admin)] -->|read zones| O[octodns-public]
  M[(pdns-managed)] -->|read zones| O
  O --> F0[PowerDnsWithSubzones<br/>fold child zones]
  F0 --> F1[root NS guards,<br/>type and name filters]
  F1 --> F2[PublicAddresses<br/>NAT rewrite, drop private]
  F2 --> F4[NetworkValueRejectlistFilter<br/>safety net]
  F4 --> F3[ProxyAll<br/>Cloudflare zones only]
  F3 --> T{target}
  T -->|Google zones| G[Google Cloud DNS]
  T -->|Cloudflare zones| CF[Cloudflare]
```

Each domain has exactly one public provider. The public job reads the sources, not the primary,
so a failure of `octodns-internal` does not stop public updates. The processors are configured
per zone in the octoDNS config; see [Split horizon](split-horizon.md) and
[Configuration](configuration.md).

## Reverse zones

A separate job (`octodns-arpa` in the example) reads the forward zones from admin and managed and
writes PTR records into the reverse zones of the primary with octoDNS's `auto_arpa` manager
option. It is a separate job so that an error in PTR generation never stops `octodns-internal`.
The reverse zones are served by `pdns-serve` like any other zone.
