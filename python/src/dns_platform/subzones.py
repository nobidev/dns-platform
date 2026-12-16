# Copyright 2026 NobiDev
# SPDX-License-Identifier: Apache-2.0
"""PowerDNS source that folds child zones into their parent.

A public provider holds one zone per domain, while PowerDNS may hold child zones (for example
a zone delegated to cert-manager or ExternalDNS). PowerDnsWithSubzones reads each child zone
listed in `subzones` and adds its records to the parent, without the child apex NS records.
"""

from octodns.record import Record
from octodns.zone import Zone
from octodns_powerdns import PowerDnsProvider


class PowerDnsWithSubzones(PowerDnsProvider):
    def __init__(self, id, subzones=None, **kwargs):
        super().__init__(id, **kwargs)
        self.subzones = subzones or {}

    def populate(self, zone, target=False, lenient=False):
        exists = super().populate(zone, target=target, lenient=lenient)
        for child in self.subzones.get(zone.name, []):
            if not child.endswith("." + zone.name):
                raise ValueError(f"{child} is not under {zone.name}")
            sub = Zone(child, [])
            if not super().populate(sub, target=target, lenient=lenient):
                raise RuntimeError(f"child zone {child} not found in PowerDNS")
            prefix = child[: -len(zone.name) - 1]
            for record in sub.records:
                if record.name == "" and record._type == "NS":
                    continue  # the public zone has no delegation
                name = f"{record.name}.{prefix}" if record.name else prefix
                data = dict(record.data, type=record._type)
                zone.add_record(
                    Record.new(zone, name, data, source=self, lenient=lenient),
                    lenient=lenient,
                )
        return exists
