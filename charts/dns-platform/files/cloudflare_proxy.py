# Copyright 2026 NobiDev
# SPDX-License-Identifier: Apache-2.0
from octodns.processor.base import BaseProcessor

PROXIABLE = {"A", "AAAA", "ALIAS", "CNAME"}


class ProxyAll(BaseProcessor):
    def process_source_zone(self, desired, sources):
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
