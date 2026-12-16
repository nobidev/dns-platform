# syntax=docker/dockerfile:1
# Copyright 2026 NobiDev
# SPDX-License-Identifier: Apache-2.0
#
# PowerDNS Authoritative Server with the dns-platform init and readiness scripts.
# Build context: images/pdns

ARG PDNS_IMAGE=docker.io/powerdns/pdns-auth-51:5.1.8@sha256:4818a2084b014ac8c2e137a2c16a05ee7e42dc7af062f833ee9d253009bea758
FROM ${PDNS_IMAGE}

ARG VERSION=dev
LABEL org.opencontainers.image.title="dns-platform-pdns" \
      org.opencontainers.image.description="PowerDNS Authoritative Server 5.1 with the dns-platform init and readiness scripts" \
      org.opencontainers.image.source="https://github.com/nobidev/dns-platform" \
      org.opencontainers.image.url="https://nobidev.github.io/dns-platform/" \
      org.opencontainers.image.vendor="NobiDev" \
      org.opencontainers.image.licenses="Apache-2.0" \
      org.opencontainers.image.version="${VERSION}"

# Owned by root and read-only for the server's user; the base image's USER stays in effect.
COPY --chmod=0755 bin/ /usr/local/bin/
