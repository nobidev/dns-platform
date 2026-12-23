# Changelog

## 1.3.0

- New value `poweradmin.ingress.className`: sets `spec.ingressClassName` of the Poweradmin Ingress.
  On OpenShift, use `openshift-default`: an Ingress that has had no class for a day raises the
  alert `IngressWithoutClassName`.
- With the value empty (the default), the rendered manifests are the same as in 1.2.0, except for
  the image tags, which follow the chart version.

### Upgrading from 1.2.0

Nothing to change.

## 1.2.0

- New values `pdnsManaged.extraTsigKeys` and `pdnsPrimary.extraTsigKeys`: more TSIG keys for a server,
  each imported at start by its own init container, so that RFC 2136 clients of different trust
  (for example cert-manager and hosts outside the cluster) use separate keys. Their Secrets are
  generated with `generatedSecrets` and listed in the Reloader annotation like the other TSIG
  Secrets.
- With both values empty (the default), the rendered manifests are the same as in 1.1.0.

### Upgrading from 1.1.0

Nothing to change.

## 1.1.0

- New value `generatedSecrets`: the chart can generate the API keys, TSIG secrets and Poweradmin
  Secret with External Secrets Operator `Password` generators and `ExternalSecret` objects
  (`refreshPolicy: CreatedOnce`) instead of requiring pre-created Secrets. Off by default.
- New value `reloader`: annotates the Deployments and StatefulSets with
  `secret.reloader.stakater.com/reload` for the Secrets they read. Off by default.
- With both values off, the rendered manifests are the same as in 1.0.0.

### Upgrading from 1.0.0

Nothing to change. To generate existing Secrets, delete each one right before the upgrade that
enables `generatedSecrets` (or list it in `generatedSecrets.exclude`), then restart its readers;
on an existing Poweradmin, set the admin password to the generated value once.

## 1.0.0

- New container image `dns-platform-pdns`: PowerDNS Authoritative 5.1.8 with the commands
  `dns-platform-server-init`, `dns-platform-serve-init` and `dns-platform-serve-ready`, which
  replace the scripts that the chart used to ship in its ConfigMaps.
- New container image `dns-platform-octodns`: octoDNS 1.22.0 with the PowerDNS, Cloudflare and
  Google Cloud DNS providers and the Python package `dns_platform`.
- `images.pdns` and `images.octodns` default to these images of the chart version; new value
  `images.registry`.
- The octoDNS extensions moved into the image and were renamed:
  `subzones.PowerDnsWithSubzones` → `dns_platform.subzones.PowerDnsWithSubzones`,
  `cloudflare_proxy.ProxyAll` → `dns_platform.cloudflare_proxy.ProxyAll`,
  `public_addresses.PublicAddresses` → `dns_platform.public_addresses.PublicAddresses`.
  Update the class names in your octoDNS configs.
- `ProxyAll` accepts the `lenient` argument (no more warning from octoDNS).
- The init container rejects an `nsTtl` that is not a positive integer.
- Releases: Helm repository on GitHub Pages, OCI chart and images on `ghcr.io/nobidev`,
  documentation site.

### Upgrading from 0.2.0

1. Remove `images.pdns` and `images.octodns` overrides that point to upstream images (or replace
   them with the new images pinned by digest).
2. Rename the extension classes in `octodns.config`.
3. `helm upgrade`. The PowerDNS pods restart with the new image; data volumes are kept.

## 0.2.0

- One writer per PowerDNS server: admin (`pdns`), `pdns-managed` and the DNSSEC-signed hidden
  primary `pdns-primary`; octoDNS jobs and alerts.

## 0.1.1

- First version of the chart in this repository (no release artifacts).
