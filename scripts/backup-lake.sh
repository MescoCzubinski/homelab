#!/usr/bin/env bash
set -euo pipefail

if [ $# -ne 2 ] || [[ ! $1 =~ ^[a-z0-9-]+$ ]]; then
  echo "usage: backup-lake.sh <app> <directory>" >&2
  exit 1
fi

app=$1
dir=$2
if [ ! -d "$dir" ]; then
  echo "no directory $dir" >&2
  exit 1
fi

pod=$(kubectl get pods -n "$app" --field-selector status.phase=Running \
  -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.spec.volumes[*].persistentVolumeClaim.claimName}{"\n"}{end}' \
  | awk -v claim="$app-lake" '{ for (i = 2; i <= NF; i++) if ($i == claim) { print $1; exit } }')
if [ -z "$pod" ]; then
  echo "no running pod in namespace $app mounts $app-lake" >&2
  exit 1
fi

umask 077
file=$dir/$app-lake-$(date +%F-%H%M%S).tar
kubectl exec -n "$app" "$pod" -- tar -C /lake -cf - . >"$file.part"
tar -tf "$file.part" >/dev/null
mv "$file.part" "$file"
echo "$file"
