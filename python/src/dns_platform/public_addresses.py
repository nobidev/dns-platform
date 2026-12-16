# Copyright 2026 NobiDev
# SPDX-License-Identifier: Apache-2.0
"""Split horizon for the public push: rewrite or drop private addresses.

PowerDNS keeps the internal (private) answers. Before octoDNS pushes a zone to a public
provider, this processor replaces each private A/AAAA value that has an entry in `addresses`
with its public address, and drops every other private value. A record left without values is
dropped, and so is every CNAME or ALIAS in the same zone whose target has no records left
(chains are followed). Records in other zones that point to a dropped name are not checked.
"""

import ipaddress

from octodns.processor.base import BaseProcessor
from octodns.record import Record

DEFAULT_PRIVATE = [
    "10.0.0.0/8",
    "172.16.0.0/12",
    "192.168.0.0/16",
    "100.64.0.0/10",
    "169.254.0.0/16",
    "127.0.0.0/8",
    "fc00::/7",
    "fe80::/10",
]


class PublicAddresses(BaseProcessor):
    def __init__(self, id, addresses=None, private_ranges=None):
        super().__init__(id)
        self.private = [
            ipaddress.ip_network(n) for n in (private_ranges or DEFAULT_PRIVATE)
        ]
        self.addresses = {}
        for private, public in (addresses or {}).items():
            src = ipaddress.ip_address(private)
            dst = ipaddress.ip_address(public)
            if not self._is_private(src):
                raise ValueError(f"{id}: {private} is not in a private range")
            if self._is_private(dst):
                raise ValueError(f"{id}: {public} is in a private range")
            if src.version != dst.version:
                raise ValueError(f"{id}: {private} and {public} differ in version")
            self.addresses[src] = dst

    def _is_private(self, ip):
        return any(ip in net for net in self.private if net.version == ip.version)

    def process_source_zone(self, desired, sources, lenient=False):
        dropped = set()
        for record in list(desired.records):
            if record._type not in ("A", "AAAA"):
                continue
            values = []
            changed = False
            for value in record.values:
                ip = ipaddress.ip_address(str(value))
                if not self._is_private(ip):
                    out = str(ip)
                elif ip in self.addresses:
                    out = str(self.addresses[ip])
                    changed = True
                else:
                    changed = True
                    continue
                if out not in values:
                    values.append(out)
            if not changed:
                continue
            desired.remove_record(record)
            if not values:
                dropped.add(record.fqdn)
                continue
            data = dict(record.data, type=record._type, values=sorted(values))
            data.pop("value", None)
            desired.add_record(
                Record.new(desired, record.name, data, source=self, lenient=True),
                lenient=True,
            )
        # a CNAME/ALIAS is dropped only when nothing at all is left at its target
        dropped -= {r.fqdn for r in desired.records}
        while dropped:
            follow = set()
            for record in list(desired.records):
                if record._type in ("CNAME", "ALIAS") and record.value in dropped:
                    desired.remove_record(record)
                    follow.add(record.fqdn)
            dropped = follow
        return desired
