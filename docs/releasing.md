# Releasing

```mermaid
flowchart LR
  T[git tag v1.2.3<br/>pushed] --> V[verify: tag = chart version<br/>= package version]
  V --> I[build and push images<br/>amd64 + arm64]
  I --> C[helm package]
  C --> O[helm push<br/>oci://ghcr.io/nobidev/charts]
  O --> R[GitHub Release<br/>chart .tgz attached]
  R --> P[Pages workflow on main:<br/>docs + Helm index.yaml]
  P --> S[nobidev.github.io/dns-platform]
```

## Versions

One version number covers the chart (`version` in `Chart.yaml`), both images, the
`dns_platform` package (`__version__`) and the Git tag `v<version>`. `appVersion` is the
PowerDNS version. The CI workflow fails when these differ.

## Steps

1. Update the version in `charts/dns-platform/Chart.yaml` (`version` and the
   `artifacthub.io/images` tags) and `python/src/dns_platform/__init__.py`, and add an entry to
   `docs/changelog.md`.
2. Merge to `main` and wait for the CI workflow to pass.
3. Tag and push:

   ```bash
   git tag -s v1.2.3 -m v1.2.3
   git push origin v1.2.3
   ```

4. The release workflow builds and pushes the images, pushes the chart to the OCI registry,
   creates the GitHub Release with the chart archive, and starts the Pages workflow on `main`.

The release workflow does not run the tests again: tag only a commit of `main` whose CI passed.

## Workflows

| Workflow | Trigger | Does |
|---|---|---|
| `ci.yml` | push, pull request | version check, Python tests, shellcheck, helm lint and template, image builds without push, strict docs build |
| `release.yml` | tag `v*` | images to `ghcr.io/nobidev/dns-platform-*`, chart to `oci://ghcr.io/nobidev/charts`, GitHub Release, then starts `pages.yml` on `main` |
| `pages.yml` | push to `main` (docs), started by a release, manual | builds the docs and the Helm repository index from all GitHub Releases and deploys GitHub Pages |

The Helm repository index (`index.yaml`) is rebuilt on every Pages deployment from the chart
archives attached to the GitHub Releases, so a docs change never drops a chart version.

## Repository settings

- **Pages:** source "GitHub Actions". Deployments run from `main` only (the default rule of the
  `github-pages` environment).
- **Packages:** after the first release, set the three packages (`dns-platform-pdns`,
  `dns-platform-octodns`, `charts/dns-platform`) to public visibility and link them to the
  repository.
