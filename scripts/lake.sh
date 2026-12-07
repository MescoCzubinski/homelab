#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 1 ] || [ $# -gt 2 ] || [[ ! $1 =~ ^[a-z0-9-]+$ ]]; then
  echo "usage: lake.sh <app> [sql]" >&2
  echo "       lake.sh <app> < query.sql" >&2
  exit 1
fi

app=$1
pod=$(kubectl get pods -n "$app" --field-selector status.phase=Running \
  -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.spec.volumes[*].persistentVolumeClaim.claimName}{"\n"}{end}' \
  | awk -v claim="$app-lake" '{ for (i = 2; i <= NF; i++) if ($i == claim) { print $1; exit } }')
if [ -z "$pod" ]; then
  echo "no running pod in namespace $app mounts $app-lake" >&2
  exit 1
fi

duckdb=(duckdb -cmd ".read /app/lake.sql")
if [ $# -eq 2 ]; then
  exec kubectl exec -n "$app" "$pod" -- "${duckdb[@]}" -c "$2"
elif [ -t 0 ]; then
  exec kubectl exec -it -n "$app" "$pod" -- "${duckdb[@]}"
else
  exec kubectl exec -i -n "$app" "$pod" -- "${duckdb[@]}" -bail
fi
