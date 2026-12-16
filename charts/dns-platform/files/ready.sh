# Copyright 2026 NobiDev
# SPDX-License-Identifier: Apache-2.0
set -eu
while IFS= read -r z; do
  [ -n "$z" ] || continue
  timeout 3 sdig 127.0.0.1 5353 "$z" SOA | grep -q '^Rcode: 0 (No Error).* AA: 1,' || exit 1
done < /etc/powerdns/serve/zones
