# Copyright 2026 NobiDev
# SPDX-License-Identifier: Apache-2.0
import pytest
from octodns.record import Record
from octodns.zone import Zone

from dns_platform.public_addresses import PublicAddresses

ZONE = "example.com."


def zone_with(*records):
    zone = Zone(ZONE, [])
    for name, data in records:
        zone.add_record(Record.new(zone, name, data))
    return zone


def by_name(zone):
    return {(r.name, r._type): r for r in zone.records}


def test_rewrites_mapped_and_drops_unmapped_private_values():
    zone = zone_with(
        ("www", {"type": "A", "ttl": 300, "values": ["10.0.0.1", "10.0.0.2", "198.51.100.7"]}),
        ("db", {"type": "A", "ttl": 300, "value": "10.0.0.9"}),
        ("pub", {"type": "A", "ttl": 300, "value": "198.51.100.8"}),
    )
    out = PublicAddresses("pa", addresses={"10.0.0.1": "203.0.113.1"}).process_source_zone(zone, [])
    records = by_name(out)
    assert [str(v) for v in records[("www", "A")].values] == ["198.51.100.7", "203.0.113.1"]
    assert ("db", "A") not in records
    assert [str(v) for v in records[("pub", "A")].values] == ["198.51.100.8"]


def test_merges_duplicate_public_values():
    zone = zone_with(
        ("www", {"type": "A", "ttl": 300, "values": ["10.0.0.1", "10.0.0.2"]}),
    )
    processor = PublicAddresses(
        "pa", addresses={"10.0.0.1": "203.0.113.1", "10.0.0.2": "203.0.113.1"}
    )
    out = processor.process_source_zone(zone, [])
    assert [str(v) for v in by_name(out)[("www", "A")].values] == ["203.0.113.1"]


def test_drops_cname_chain_to_dropped_name():
    zone = zone_with(
        ("db", {"type": "A", "ttl": 300, "value": "10.0.0.9"}),
        ("alias1", {"type": "CNAME", "ttl": 300, "value": "db.example.com."}),
        ("alias2", {"type": "CNAME", "ttl": 300, "value": "alias1.example.com."}),
        ("ext", {"type": "CNAME", "ttl": 300, "value": "example.net."}),
    )
    out = PublicAddresses("pa").process_source_zone(zone, [])
    assert set(by_name(out)) == {("ext", "CNAME")}


def test_keeps_cname_when_target_keeps_other_records():
    zone = zone_with(
        ("db", {"type": "A", "ttl": 300, "value": "10.0.0.9"}),
        ("db", {"type": "AAAA", "ttl": 300, "value": "2001:db8::9"}),
        ("alias", {"type": "CNAME", "ttl": 300, "value": "db.example.com."}),
    )
    out = PublicAddresses("pa").process_source_zone(zone, [])
    assert set(by_name(out)) == {("db", "AAAA"), ("alias", "CNAME")}


def test_ipv6_private_range():
    zone = zone_with(
        ("v6", {"type": "AAAA", "ttl": 300, "values": ["fd00::1", "2001:db8::1"]}),
    )
    out = PublicAddresses("pa").process_source_zone(zone, [])
    assert [str(v) for v in by_name(out)[("v6", "AAAA")].values] == ["2001:db8::1"]


@pytest.mark.parametrize(
    "addresses",
    [
        {"198.51.100.1": "203.0.113.1"},  # source not private
        {"10.0.0.1": "10.0.0.2"},  # target private
        {"10.0.0.1": "2001:db8::1"},  # version mismatch
    ],
)
def test_rejects_invalid_mappings(addresses):
    with pytest.raises(ValueError):
        PublicAddresses("pa", addresses=addresses)


def test_custom_private_ranges():
    zone = zone_with(("x", {"type": "A", "ttl": 300, "value": "198.18.0.1"}))
    processor = PublicAddresses("pa", private_ranges=["198.18.0.0/15"])
    assert by_name(processor.process_source_zone(zone, [])) == {}
