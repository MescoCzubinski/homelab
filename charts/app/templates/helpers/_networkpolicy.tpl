{{/* The app's own pods, without the Postgres server. */}}
{{- define "app.appPodSelector" -}}
matchExpressions:
  - key: cnpg.io/cluster
    operator: DoesNotExist
{{- end }}
