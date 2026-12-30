#!/usr/bin/env bash
# Prints a Markdown list of direct dependencies that have a newer major version.
# Go publishes majors under a new module path (/v4 -> /v5), so Dependabot and
# `go list -u` do not report them.
set -euo pipefail

deps=$(go mod edit -json | jq -r '.Require[] | select(.Indirect | not) | "\(.Path) \(.Version)"')

while read -r path version; do
  # Fail loudly if modules cannot be resolved, instead of reporting "no updates".
  go list -m "$path@$version" > /dev/null

  base=$path major=1
  if [[ $path =~ ^(.+)/v([0-9]+)$ ]]; then
    base=${BASH_REMATCH[1]} major=${BASH_REMATCH[2]}
  fi

  newest=
  while candidate=$(go list -m -f '{{.Version}}' "$base/v$((major + 1))@latest" 2>/dev/null); do
    major=$((major + 1))
    [[ $candidate == *-* ]] || newest="$base/v$major $candidate" # skip pre-releases
  done

  if [ -n "$newest" ]; then
    echo "- \`$path $version\` → \`$newest\`"
  fi
done <<< "$deps"
