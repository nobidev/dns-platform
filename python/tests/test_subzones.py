# Copyright 2026 NobiDev
# SPDX-License-Identifier: Apache-2.0
import pytest
from octodns.record import Record
from octodns.zone import Zone
from octodns_powerdns import PowerDnsProvider

from dns_platform.subzones import PowerDnsWithSubzones

DATA = {
    "example.com.": [("www", {"type": "A", "ttl": 300, "value": "198.51.100.1"})],
    "k8s.example.com.": [
        ("", {"type": "NS", "ttl": 300, "values": ["ns1.example.com.", "ns2.example.com."]}),
        ("", {"type": "A", "ttl": 300, "value": "198.51.100.2"}),
        ("app", {"type": "A", "ttl": 300, "value": "198.51.100.3"}),
    ],
}


@pytest.fixture
def fake_populate(monkeypatch):
    def populate(self, zone, target=False, lenient=False):
        if zone.name not in DATA:
            return False
        for name, data in DATA[zone.name]:
            zone.add_record(Record.new(zone, name, data, source=self))
        return True

    monkeypatch.setattr(PowerDnsProvider, "populate", populate)


def provider(subzones):
    return PowerDnsWithSubzones("pdns", host="127.0.0.1", api_key="test", subzones=subzones)


def test_folds_child_zone_without_apex_ns(fake_populate):
    zone = Zone("example.com.", [])
    assert provider({"example.com.": ["k8s.example.com."]}).populate(zone)
    names = {(r.name, r._type) for r in zone.records}
    assert names == {("www", "A"), ("k8s", "A"), ("app.k8s", "A")}


def test_rejects_child_outside_parent(fake_populate):
    with pytest.raises(ValueError):
        provider({"example.com.": ["example.net."]}).populate(Zone("example.com.", []))


def test_missing_child_zone_fails(fake_populate):
    with pytest.raises(RuntimeError):
        provider({"example.com.": ["missing.example.com."]}).populate(Zone("example.com.", []))
