{{- define "app.postgresName" -}}
{{ .Release.Name }}-pg
{{- end }}

{{- define "app.lakeName" -}}
{{ .Release.Name }}-lake
{{- end }}
