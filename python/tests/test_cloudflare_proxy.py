# Copyright 2026 NobiDev
# SPDX-License-Identifier: Apache-2.0
from octodns.record import Record
from octodns.zone import Zone

from dns_platform.cloudflare_proxy import ProxyAll


def test_proxies_only_proxiable_types():
    zone = Zone("example.com.", [])
    zone.add_record(Record.new(zone, "www", {"type": "A", "ttl": 300, "value": "198.51.100.1"}))
    zone.add_record(Record.new(zone, "cdn", {"type": "CNAME", "ttl": 300, "value": "example.net."}))
    zone.add_record(
        Record.new(
            zone, "", {"type": "MX", "ttl": 300, "value": {"preference": 10, "exchange": "mx.example.net."}}
        )
    )
    out = ProxyAll("cf").process_source_zone(zone, [], lenient=False)
    records = {(r.name, r._type): r for r in out.records}
    for key in (("www", "A"), ("cdn", "CNAME")):
        assert records[key].ttl == 1
        assert records[key].octodns["cloudflare"] == {"proxied": True, "auto-ttl": True}
    assert records[("", "MX")].ttl == 300
    assert "cloudflare" not in (records[("", "MX")].octodns or {})
