#!/usr/bin/env bash
set -euo pipefail

[[ $(git rev-parse --is-shallow-repository) == false ]] || {
    echo 'Skanowanie wymaga pełnej historii Git.' >&2
    exit 1
}
[[ $(uname -m) == x86_64 ]] || {
    echo 'Ta wersja instalatora Gitleaks wymaga Linux x86_64.' >&2
    exit 1
}

version=8.30.1
checksum=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
artifact="gitleaks_${version}_linux_x64.tar.gz"
curl --fail --silent --show-error --location --max-time 60 \
    "https://github.com/gitleaks/gitleaks/releases/download/v$version/$artifact" -o "$temp/$artifact"
printf '%s  %s\n' "$checksum" "$temp/$artifact" | sha256sum --check --status
tar -xzf "$temp/$artifact" -C "$temp" gitleaks

scan() {
    local mode=$1 status=0
    shift
    "$temp/gitleaks" "$mode" "$@" --redact=100 --no-banner --exit-code 42 >/dev/null 2>&1 || status=$?
    case $status in
        0) printf 'Gitleaks %s: brak wykrytych sekretów.\n' "$mode" ;;
        42) printf 'Gitleaks %s: wykryto sekret. Przebieg zatrzymany.\n' "$mode" >&2 ;;
        *) printf 'Gitleaks %s: błąd skanowania (kod %s).\n' "$mode" "$status" >&2 ;;
    esac
    return "$status"
}
files_status=0
history_status=0
scan dir . || files_status=$?
scan git . --log-opts='--all' || history_status=$?
if (( files_status != 0 )); then exit "$files_status"; fi
exit "$history_status"
