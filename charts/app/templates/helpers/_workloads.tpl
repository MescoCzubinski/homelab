{{/* The workload with the top-level image as its default, and the Postgres connection when it uses Postgres or the lake, whose catalog is in Postgres. */}}
{{- define "app.withDefaults" -}}
{{- $workload := mergeOverwrite (dict "image" (deepCopy (.root.Values.image | default dict))) (deepCopy .workload) }}
{{- if or $workload.postgres $workload.lake }}
{{- $secretEnv := $workload.secretEnv | default dict }}
{{- $keys := dict "DATABASE_URL" "uri" "PGHOST" "host" "PGPORT" "port" "PGDATABASE" "dbname" "PGUSER" "username" "PGPASSWORD" "password" }}
{{- range $name, $key := $keys }}
{{- if hasKey $secretEnv $name }}
{{- fail (printf "%s: %s comes from postgres or lake, remove it from secretEnv" $workload.name $name) }}
{{- end }}
{{- $_ := set $secretEnv $name (printf "%s-app/%s" (include "app.postgresName" $.root) $key) }}
{{- end }}
{{- $_ := set $workload "secretEnv" $secretEnv }}
{{- end }}
{{- toYaml $workload }}
{{- end }}

{{- define "app.workloads" -}}
{{- $workloads := list }}
{{- range .Values.components }}
{{- $workloads = append $workloads (fromYaml (include "app.withDefaults" (dict "root" $ "workload" .))) }}
{{- end }}
{{- toYaml $workloads }}
{{- end }}

{{- define "app.jobs" -}}
{{- $jobs := list }}
{{- range .Values.jobs }}
{{- $jobs = append $jobs (fromYaml (include "app.withDefaults" (dict "root" $ "workload" .))) }}
{{- end }}
{{- toYaml $jobs }}
{{- end }}
