# dns-platform

[![CI](https://github.com/nobidev/dns-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/nobidev/dns-platform/actions/workflows/ci.yml)

An authoritative DNS platform for Kubernetes and OpenShift: a Helm chart and two container images,
released together. Documentation: <https://nobidev.github.io/dns-platform/>.

PowerDNS servers each have exactly one writer: an admin server edited through the PowerAdmin web
UI and, as optional components, a managed server written only by ExternalDNS and cert-manager
(RFC 2136) and an optionally DNSSEC-signed hidden primary written only by octoDNS. Secondary
servers behind a LoadBalancer transfer their zones from the server named in
`pdnsServe.primaryService` (the admin server by default, typically the hidden primary when it is
enabled), and octoDNS can also synchronise the zones to public providers (Google Cloud DNS,
Cloudflare), with private addresses rewritten to their public (NAT) addresses.

```mermaid
flowchart LR
  ui([Poweradmin]) --> admin[(pdns admin)]
  ed([ExternalDNS, cert-manager]) --> managed[(pdns-managed)]
  admin --> octo{{octoDNS}}
  managed --> octo
  octo --> primary[(pdns-primary<br/>DNSSEC)]
  primary -->|AXFR + TSIG| serve[pdns-serve]
  octo --> public([Google Cloud DNS / Cloudflare])
```

## Install

```bash
helm repo add dns-platform https://nobidev.github.io/dns-platform
helm upgrade --install dns-platform dns-platform/dns-platform --version 1.0.0 \
  -n dns-system -f my-values.yaml
```

or `oci://ghcr.io/nobidev/charts/dns-platform`. See the
[installation guide](https://nobidev.github.io/dns-platform/installation/).

## Repository layout

| Path | Content |
|---|---|
| [`charts/dns-platform`](charts/dns-platform) | Helm chart; its README lists every value |
| [`images/pdns`](images/pdns) | Image `ghcr.io/nobidev/dns-platform-pdns`: PowerDNS with the init and readiness commands |
| [`images/octodns`](images/octodns) | Image `ghcr.io/nobidev/dns-platform-octodns`: octoDNS, providers and the `dns_platform` package |
| [`python`](python) | Python package `dns_platform` (split horizon, Cloudflare proxy, PowerDNS child zones) and its tests |
| [`docs`](docs), [`mkdocs.yml`](mkdocs.yml) | Documentation site |
| [`.github/workflows`](.github/workflows) | CI, release (images, chart, GitHub Release) and GitHub Pages |
| [`ci`](ci) | Test values for CI |

Releases follow [docs/releasing.md](docs/releasing.md): one version for the chart, both images
and the Git tag.

## License

Copyright 2026 NobiDev.

Licensed under the Apache License, Version 2.0 (the "License"); you may not use these files except
in compliance with the License. You may obtain a copy of the License in [`LICENSE`](LICENSE) or at
https://www.apache.org/licenses/LICENSE-2.0.

Unless required by applicable law or agreed to in writing, software distributed under the License
is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or
implied. See the License for the specific language governing permissions and limitations under the
License.
