# dns-platform

Helm chart for an authoritative DNS platform on Kubernetes and OpenShift, built from PowerDNS
servers that each have exactly one writer: an admin server edited through the PowerAdmin web UI and,
as optional components, a managed server written only by ExternalDNS and cert-manager (RFC 2136) and
an optionally DNSSEC-signed hidden primary written only by octoDNS. Secondary servers behind a
LoadBalancer transfer their zones from the server named in `pdnsServe.primaryService` (the admin
server by default, typically the hidden primary when it is enabled), and octoDNS can also
synchronise the zones to public providers (Google Cloud DNS, Cloudflare).

The chart is in [`charts/dns-platform`](charts/dns-platform); its README lists the prerequisites,
values and installation steps.

```bash
helm upgrade --install dns-platform charts/dns-platform -n dns-system -f my-values.yaml
```

## License

Copyright 2026 NobiDev.

Licensed under the Apache License, Version 2.0 (the "License"); you may not use these files except
in compliance with the License. You may obtain a copy of the License in [`LICENSE`](LICENSE) or at
https://www.apache.org/licenses/LICENSE-2.0.

Unless required by applicable law or agreed to in writing, software distributed under the License
is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or
implied. See the License for the specific language governing permissions and limitations under the
License.
