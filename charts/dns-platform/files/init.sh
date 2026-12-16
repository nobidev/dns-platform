# Copyright 2026 NobiDev
# SPDX-License-Identifier: Apache-2.0
set -eu
set -- $(getent hosts {{ .Values.pdnsServe.primaryService }}.{{ .Release.Namespace }}.svc.cluster.local)
primary=${1:?cannot resolve the primary service}
pdnsutil tsigkey import pdns-serve hmac-sha256 "$TSIG_SECRET" >/dev/null
while IFS= read -r z; do
  [ -n "$z" ] || continue
  pdnsutil zone list "$z" >/dev/null 2>&1 || pdnsutil zone create-secondary "$z" "$primary"
  pdnsutil tsigkey activate "$z" pdns-serve secondary
done < /etc/powerdns/serve/zones
