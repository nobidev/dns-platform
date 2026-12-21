{{/*
Image of a component: the value of images.<name> when set, otherwise the dns-platform image of
this chart version (ghcr.io/nobidev/dns-platform-<name>:<chart version>).
Arguments: root (the chart context), name (pdns or octodns).
*/}}
{{- define "dns-platform.image" -}}
{{- $v := index .root.Values.images .name -}}
{{- if $v -}}
{{- $v -}}
{{- else -}}
{{- printf "%s/dns-platform-%s:%s" .root.Values.images.registry .name .root.Chart.Version -}}
{{- end -}}
{{- end -}}

{{/*
Secrets read by the enabled components, as JSON: Secret name -> kind (api-key, tsig or
poweradmin). A name shared by several components appears once; one name with two kinds fails.
Argument: the chart context.
*/}}
{{- define "dns-platform.secretKinds" -}}
{{- $v := .Values -}}
{{- $pairs := list -}}
{{- if $v.pdns.enabled }}{{ $pairs = append $pairs (list $v.apiKeySecret "api-key") }}{{ end -}}
{{- range $server := list $v.pdnsManaged $v.pdnsPrimary -}}
{{- if $server.enabled -}}
{{- $pairs = append $pairs (list $server.apiKeySecret "api-key") -}}
{{- if $server.tsig.name }}{{ $pairs = append $pairs (list $server.tsig.secret "tsig") }}{{ end -}}
{{- range $server.extraTsigKeys }}{{ $pairs = append $pairs (list .secret "tsig") }}{{ end -}}
{{- end -}}
{{- end -}}
{{- if $v.pdnsServe.enabled }}{{ $pairs = append $pairs (list $v.pdnsServe.tsigSecret "tsig") }}{{ end -}}
{{- if $v.poweradmin.enabled }}{{ $pairs = append $pairs (list $v.poweradmin.secret "poweradmin") }}{{ end -}}
{{- $kinds := dict -}}
{{- range $pairs -}}
{{- $name := index . 0 -}}
{{- $kind := index . 1 -}}
{{- if not $name }}{{ fail (printf "a Secret name of kind %s is empty" $kind) }}{{ end -}}
{{- if and (hasKey $kinds $name) (ne (get $kinds $name) $kind) -}}
{{- fail (printf "Secret %s is used as %s and as %s" $name (get $kinds $name) $kind) -}}
{{- end -}}
{{- $_ := set $kinds $name $kind -}}
{{- end -}}
{{- toJson $kinds -}}
{{- end -}}

{{/*
metadata.annotations of a workload for Reloader: restart it when one of the listed Secrets
changes. Empty when reloader.enabled is false. Arguments: root (the chart context), secrets
(list of Secret names).
*/}}
{{- define "dns-platform.reloaderAnnotations" -}}
{{- if .root.Values.reloader.enabled -}}
annotations:
  secret.reloader.stakater.com/reload: {{ join "," (uniq (compact .secrets)) | quote }}
{{- end -}}
{{- end -}}
