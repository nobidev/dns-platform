{{/*
A single-replica PowerDNS server with its own LMDB volume and API key: ConfigMap, Services
<name> (DNS) and <name>-api (HTTP API), StatefulSet and NetworkPolicy. Used for pdns-managed
and pdns-primary. Arguments: root (the chart context), name, values (the server's values).
*/}}
{{- define "dns-platform.pdnsServer" -}}
{{- $root := .root -}}
{{- $name := .name -}}
{{- $v := .values -}}
{{- $zones := "" -}}
{{- range $v.zones }}{{ $zones = printf "%s%s\n" $zones . }}{{ end -}}
{{- $data := merge (dict "api.conf.j2" ($root.Files.Get "files/api.conf.j2") "zones" $zones) $v.config -}}
{{- $tsigSecrets := list $v.apiKeySecret (ternary $v.tsig.secret "" (not (empty $v.tsig.name))) -}}
{{- $extraNames := dict -}}
{{- range $i, $k := $v.extraTsigKeys -}}
{{- if not (regexMatch "^[A-Za-z0-9]([A-Za-z0-9.-]{0,61}[A-Za-z0-9])?$" (toString $k.name)) -}}
{{- fail (printf "%s.extraTsigKeys[%d].name must be a DNS label or name, got %q" $name $i (toString $k.name)) -}}
{{- end -}}
{{- if not $k.secret }}{{ fail (printf "%s.extraTsigKeys[%d].secret is required" $name $i) }}{{ end -}}
{{- if or (hasKey $extraNames $k.name) (eq $k.name $v.tsig.name) -}}
{{- fail (printf "%s: TSIG key %s is listed twice" $name $k.name) -}}
{{- end -}}
{{- $_ := set $extraNames $k.name true -}}
{{- $tsigSecrets = append $tsigSecrets $k.secret -}}
{{- end -}}
apiVersion: v1
kind: ConfigMap
metadata:
  name: {{ $name }}
  namespace: {{ $root.Release.Namespace }}
data:
  {{- toYaml $data | nindent 2 }}
---
apiVersion: v1
kind: Service
metadata:
  name: {{ $name }}
  namespace: {{ $root.Release.Namespace }}
spec:
  selector:
    app: {{ $name }}
  ports:
  - name: dns-udp
    protocol: UDP
    port: 53
    targetPort: 5353
  - name: dns-tcp
    protocol: TCP
    port: 53
    targetPort: 5353
---
apiVersion: v1
kind: Service
metadata:
  name: {{ $name }}-api
  namespace: {{ $root.Release.Namespace }}
spec:
  selector:
    app: {{ $name }}
  ports:
  - name: api
    protocol: TCP
    port: 8081
    targetPort: 8081
---
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: {{ $name }}
  namespace: {{ $root.Release.Namespace }}
  {{- with include "dns-platform.reloaderAnnotations" (dict "root" $root "secrets" $tsigSecrets) }}
  {{- . | nindent 2 }}
  {{- end }}
spec:
  serviceName: {{ $name }}
  replicas: 1
  selector:
    matchLabels:
      app: {{ $name }}
  template:
    metadata:
      labels:
        app: {{ $name }}
      annotations:
        checksum/config: {{ toYaml $data | sha256sum }}
    spec:
      {{- with $v.affinity }}
      affinity:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      securityContext:
        runAsNonRoot: true
        seccompProfile:
          type: RuntimeDefault
      initContainers:
      - name: init
        image: {{ include "dns-platform.image" (dict "root" $root "name" "pdns") }}
        command:
        - dns-platform-server-init
        env:
        - name: TSIG_NAME
          value: {{ $v.tsig.name | quote }}
        {{- if $v.tsig.name }}
        - name: TSIG_SECRET
          valueFrom:
            secretKeyRef:
              name: {{ required (printf "%s.tsig.secret is required with tsig.name" $name) $v.tsig.secret }}
              key: secret
        {{- end }}
        - name: NAMESERVERS
          value: {{ join " " $v.nameservers | quote }}
        - name: NS_TTL
          value: {{ $v.nsTtl | quote }}
        - name: DNSSEC
          value: {{ ternary "yes" "no" $v.dnssec | quote }}
        - name: AXFR_TSIG
          value: {{ ternary "yes" "no" $v.axfrTsig | quote }}
        resources:
          {{- toYaml $v.initResources | nindent 10 }}
        securityContext:
          allowPrivilegeEscalation: false
          readOnlyRootFilesystem: true
          capabilities:
            drop:
            - ALL
        volumeMounts:
        - name: config
          mountPath: /etc/powerdns/pdns.conf
          subPath: pdns.conf
        - name: config
          mountPath: /etc/powerdns/server
        - name: tmp
          mountPath: /tmp
        - name: data
          mountPath: /var/lib/powerdns
      {{- range $i, $k := $v.extraTsigKeys }}
      - name: tsig-extra-{{ $i }}
        image: {{ include "dns-platform.image" (dict "root" $root "name" "pdns") }}
        command:
        - /bin/sh
        - -c
        - pdnsutil tsigkey import "$TSIG_NAME" hmac-sha256 "$TSIG_SECRET" >/dev/null
        env:
        - name: TSIG_NAME
          value: {{ $k.name | quote }}
        - name: TSIG_SECRET
          valueFrom:
            secretKeyRef:
              name: {{ $k.secret }}
              key: secret
        resources:
          {{- toYaml $v.initResources | nindent 10 }}
        securityContext:
          allowPrivilegeEscalation: false
          readOnlyRootFilesystem: true
          capabilities:
            drop:
            - ALL
        volumeMounts:
        - name: config
          mountPath: /etc/powerdns/pdns.conf
          subPath: pdns.conf
        - name: config
          mountPath: /etc/powerdns/server
        - name: tmp
          mountPath: /tmp
        - name: data
          mountPath: /var/lib/powerdns
      {{- end }}
      containers:
      - name: pdns
        image: {{ include "dns-platform.image" (dict "root" $root "name" "pdns") }}
        env:
        - name: TEMPLATE_FILES
          value: api
        - name: PDNS_API_KEY
          valueFrom:
            secretKeyRef:
              name: {{ $v.apiKeySecret }}
              key: api-key
        ports:
        - name: dns-udp
          protocol: UDP
          containerPort: 5353
        - name: dns-tcp
          protocol: TCP
          containerPort: 5353
        - name: api
          protocol: TCP
          containerPort: 8081
        readinessProbe:
          tcpSocket:
            port: 5353
          periodSeconds: 10
        livenessProbe:
          tcpSocket:
            port: 5353
          initialDelaySeconds: 30
          periodSeconds: 20
        resources:
          {{- toYaml $v.resources | nindent 10 }}
        securityContext:
          allowPrivilegeEscalation: false
          readOnlyRootFilesystem: true
          capabilities:
            drop:
            - ALL
        volumeMounts:
        - name: config
          mountPath: /etc/powerdns/pdns.conf
          subPath: pdns.conf
        - name: config
          mountPath: /etc/powerdns/templates.d/api.j2
          subPath: api.conf.j2
        - name: config
          mountPath: /etc/powerdns/server
        - name: conf-d
          mountPath: /etc/powerdns/pdns.d
        - name: run
          mountPath: /var/run/pdns
        - name: tmp
          mountPath: /tmp
        - name: data
          mountPath: /var/lib/powerdns
      volumes:
      - name: config
        configMap:
          name: {{ $name }}
      - name: conf-d
        emptyDir:
          medium: Memory
          sizeLimit: 1Mi
      - name: run
        emptyDir:
          sizeLimit: 1Mi
      - name: tmp
        emptyDir:
          sizeLimit: 64Mi
  volumeClaimTemplates:
  - metadata:
      name: data
    spec:
      accessModes:
      - ReadWriteOnce
      {{- with $v.persistence.storageClassName }}
      storageClassName: {{ . }}
      {{- end }}
      resources:
        requests:
          storage: {{ $v.persistence.size }}
{{- if $v.networkPolicy.enabled }}
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: {{ $name }}
  namespace: {{ $root.Release.Namespace }}
spec:
  podSelector:
    matchLabels:
      app: {{ $name }}
  policyTypes:
  - Ingress
  ingress:
  - ports:
    - protocol: UDP
      port: 5353
    - protocol: TCP
      port: 5353
  - from:
    - podSelector: {}
    ports:
    - protocol: TCP
      port: 8081
{{- end }}
{{- end }}
