# dns-platform

Helm chart for an authoritative DNS platform on Kubernetes and OpenShift: a PowerDNS primary,
PowerDNS secondary servers behind a LoadBalancer, the PowerAdmin web UI, octoDNS synchronisation
to public providers (Google Cloud DNS, Cloudflare) and ExternalDNS.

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
