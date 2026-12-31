#!/usr/bin/env bash
set -euo pipefail

if [ $# -ne 2 ] || [[ ! $1 =~ ^[a-z0-9-]+$ ]]; then
  echo "usage: backup-psql.sh <app> <directory>" >&2
  exit 1
fi

app=$1
dir=$2
if [ ! -d "$dir" ]; then
  echo "no directory $dir" >&2
  exit 1
fi

pod=$(kubectl get cluster "$app-pg" -n "$app" -o jsonpath='{.status.currentPrimary}')
if [ -z "$pod" ]; then
  echo "no primary for $app-pg in namespace $app" >&2
  exit 1
fi

umask 077
file=$dir/$app-psql-$(date +%F-%H%M%S).dump
kubectl exec -n "$app" "$pod" -c postgres -- pg_dump -Fc -d "$app" >"$file.part"
mv "$file.part" "$file"
echo "$file"
