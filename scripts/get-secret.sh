#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 1 ] || [ $# -gt 4 ] || [[ ! $1 =~ ^[a-z0-9-]+$ ]] || [[ ! ${2-x} =~ ^[a-z0-9.-]+$ ]] \
  || [[ ! ${3-x} =~ ^[-._a-zA-Z0-9]+$ ]] || [ "${4-local}" != local ]; then
  echo "usage: get-secret.sh <namespace> [name] [key]" >&2
  echo "       get-secret.sh <namespace> [name] [key] local" >&2
  exit 1
fi

namespace=$1
name=${2:-}
key=${3:-}
source=server

if [ $# -eq 4 ]; then
  source=local
elif [ "$key" = local ]; then
  source=local
  key=""
elif [ $# -eq 2 ] && [ "$name" = local ]; then
  source=local
  name=""
fi

if [ "$source" = local ]; then
  root=$(git rev-parse --show-toplevel)
  file=""
  for tier in apps tools infra; do
    if [ -f "$root/$tier/$namespace/sealed-secret.yaml" ]; then
      file=$root/$tier/$namespace/sealed-secret.yaml
    fi
  done
  if [ -z "$file" ]; then
    echo "no sealed-secret.yaml in apps/$namespace, tools/$namespace or infra/$namespace" >&2
    exit 1
  fi
fi

if [ -z "$name" ]; then
  if [ "$source" = local ]; then
    exec awk '/^  name: / { print $2 }' "$file"
  fi
  exec kubectl get secrets -n "$namespace" -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}'
fi

if [ "$source" = local ]; then
  sealed=$(awk -v name="$name" '
    /^---$/ { target = 0; doc = "" }
    { doc = doc $0 "\n" }
    $0 == "  name: " name { target = 1; printf "%s", doc; next }
    target { print }
  ' "$file")
  if [ -z "$sealed" ]; then
    echo "no secret $name in $file" >&2
    exit 1
  fi
  keys=$(awk '/^  [^ ]/ { inenc = ($1 == "encryptedData:"); next } inenc && /^    / { sub(/:$/, "", $1); print $1 }' <<<"$sealed")
else
  keys=$(kubectl get secret "$name" -n "$namespace" -o go-template='{{range $key, $_ := .data}}{{$key}}{{"\n"}}{{end}}')
fi

if [ -z "$key" ]; then
  echo "$keys"
  exit
fi
if ! grep -qxF -- "$key" <<<"$keys"; then
  echo "no key $key in secret $namespace/$name ($source)" >&2
  exit 1
fi
if [ ! -t 0 ]; then
  echo "values are printed only when run from a terminal" >&2
  exit 1
fi

if [ "$source" = local ]; then
  private_keys=$(kubectl get secrets -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key -o json)
  value=$(kubeseal --recovery-unseal --recovery-private-key <(printf '%s' "$private_keys") -o yaml <<<"$sealed" \
    | awk -v key="$key:" '/^[^ ]/ { indata = ($1 == "data:") } indata && $1 == key { print $2 }')
else
  value=$(kubectl get secret "$name" -n "$namespace" -o go-template="{{index .data \"$key\"}}")
fi

base64 -d <<<"$value"
if [ -t 1 ]; then
  echo
fi
