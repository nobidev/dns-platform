# syntax=docker/dockerfile:1
# Copyright 2026 NobiDev
# SPDX-License-Identifier: Apache-2.0
#
# octoDNS with the PowerDNS, Cloudflare and Google Cloud DNS providers and the dns_platform
# extensions. Build context: the repository root.

ARG PYTHON_IMAGE=docker.io/library/python:3.13-slim@sha256:168d3a5d10f2152f8e8d77b6843ac82c22a846cfefeef7afdf9aa630404e82a7

FROM ${PYTHON_IMAGE} AS build
ENV PIP_DISABLE_PIP_VERSION_CHECK=1 PIP_NO_CACHE_DIR=1 PYTHONDONTWRITEBYTECODE=1
RUN python -m venv /opt/octodns
COPY images/octodns/requirements.txt /tmp/requirements.txt
RUN /opt/octodns/bin/pip install -r /tmp/requirements.txt
COPY python/ /tmp/dns-platform/
RUN /opt/octodns/bin/pip install /tmp/dns-platform \
 && /opt/octodns/bin/python -c "import dns_platform.public_addresses, dns_platform.cloudflare_proxy, dns_platform.subzones, octodns_cloudflare, octodns_googlecloud"

FROM ${PYTHON_IMAGE}
ARG VERSION=dev
LABEL org.opencontainers.image.title="dns-platform-octodns" \
      org.opencontainers.image.description="octoDNS with the PowerDNS, Cloudflare and Google Cloud DNS providers and the dns-platform extensions" \
      org.opencontainers.image.source="https://github.com/nobidev/dns-platform" \
      org.opencontainers.image.url="https://nobidev.github.io/dns-platform/" \
      org.opencontainers.image.vendor="NobiDev" \
      org.opencontainers.image.licenses="Apache-2.0" \
      org.opencontainers.image.version="${VERSION}"
ENV PATH=/opt/octodns/bin:$PATH \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    HOME=/tmp
COPY --from=build /opt/octodns /opt/octodns
# Numeric user, so that runAsNonRoot can verify it; OpenShift assigns its own UID.
USER 65532:65532
WORKDIR /tmp
ENTRYPOINT ["octodns-sync"]
CMD ["--help"]
