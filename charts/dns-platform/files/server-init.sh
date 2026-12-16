# Copyright 2026 NobiDev
# SPDX-License-Identifier: Apache-2.0
set -eu
# Prepares the LMDB database of pdns-managed or pdns-primary before the server starts:
# imports the TSIG key, creates missing zones (SOA from default-soa-content, plus the apex NS
# records in NAMESERVERS with NS_TTL), and optionally signs them and allows TSIG-signed zone
# transfers.
if [ "$AXFR_TSIG" = yes ] && [ -z "$TSIG_NAME" ]; then
  echo "axfrTsig needs tsig.name" >&2
  exit 1
fi
if [ -n "$TSIG_NAME" ]; then
  pdnsutil tsigkey import "$TSIG_NAME" hmac-sha256 "$TSIG_SECRET" >/dev/null
fi
while IFS= read -r z; do
  [ -n "$z" ] || continue
  if ! pdnsutil zone list "$z" >/dev/null 2>&1; then
    pdnsutil zone create "$z" >/dev/null
    pdnsutil metadata set "$z" SOA-EDIT-API DEFAULT
    if [ -n "$NAMESERVERS" ]; then
      # unquoted on purpose: one argument per name server
      pdnsutil rrset add "$z" "$z." NS "$NS_TTL" $NAMESERVERS >/dev/null
    fi
  fi
  if [ "$DNSSEC" = yes ] && pdnsutil zone show "$z" | grep -q '^Zone is not actively secured'; then
    pdnsutil zone secure "$z" >/dev/null
  fi
  if [ "$AXFR_TSIG" = yes ]; then
    pdnsutil tsigkey activate "$z" "$TSIG_NAME" primary >/dev/null
  fi
done < /etc/powerdns/server/zones
