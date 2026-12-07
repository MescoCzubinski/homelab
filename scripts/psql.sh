#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 1 ] || [ $# -gt 2 ] || [[ ! $1 =~ ^[a-z0-9-]+$ ]]; then
  echo "usage: psql.sh <app> [sql]" >&2
  echo "       psql.sh <app> < query.sql" >&2
  exit 1
fi

app=$1
pod=$(kubectl get cluster "$app-pg" -n "$app" -o jsonpath='{.status.currentPrimary}')
if [ -z "$pod" ]; then
  echo "no primary for $app-pg in namespace $app" >&2
  exit 1
fi

psql=(kubectl exec -n "$app" "$pod" -c postgres)
if [ $# -eq 2 ]; then
  exec "${psql[@]}" -- psql -d "$app" -c "$2"
elif [ -t 0 ]; then
  exec "${psql[@]}" -it -- psql -d "$app"
else
  exec "${psql[@]}" -i -- psql -d "$app" -v ON_ERROR_STOP=1
fi
