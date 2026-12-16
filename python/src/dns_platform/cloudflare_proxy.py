# Copyright 2026 NobiDev
# SPDX-License-Identifier: Apache-2.0
"""Cloudflare proxy for every record that Cloudflare can proxy.

Sets octodns.cloudflare.proxied and auto-ttl on each A, AAAA, ALIAS and CNAME record of the source
zone, so that CloudflareProvider pushes them as proxied records with automatic TTL.
"""

from octodns.processor.base import BaseProcessor

PROXIABLE = {"A", "AAAA", "ALIAS", "CNAME"}


class ProxyAll(BaseProcessor):
    def process_source_zone(self, desired, sources, lenient=False):
        for record in list(desired.records):
            if record._type not in PROXIABLE:
                continue
            record = record.copy()
            meta = dict(record.octodns or {})
            meta["cloudflare"] = {"proxied": True, "auto-ttl": True}
            record.octodns = meta
            record.ttl = 1
            desired.add_record(record, replace=True, lenient=True)
        return desired
