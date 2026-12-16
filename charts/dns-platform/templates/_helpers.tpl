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
