#!/bin/bash
set -euo pipefail

base=$1
zone=$2
file=$3
image=$4

if [[ $base =~ ^0{40}$ ]]; then
    echo 'Pierwszy push gałęzi: brak wersji bazowej.'
    exit 0
fi
[[ $base =~ ^[0-9a-f]{40}$ ]]
if ! git cat-file -e "$base^{commit}" 2>/dev/null; then
    git fetch --no-tags origin "$base"
fi

path=bind-config/$file
if ! git cat-file -e "$base:$path" 2>/dev/null; then
    echo "Nowa strefa: $zone."
    exit 0
fi
if git diff --quiet "$base" HEAD -- "$path"; then
    echo "Strefa $zone bez zmian."
    exit 0
fi

reference=$(mktemp)
trap 'rm -f -- "$reference"' EXIT
git show "$base:$path" > "$reference"
chmod 0644 "$reference"
old_result=$(docker run --rm --mount "type=bind,src=$reference,dst=/tmp/reference-zone,readonly" \
    "$image" named-checkzone "$zone" /tmp/reference-zone)
new_result=$(docker run --rm "$image" named-checkzone "$zone" "/etc/bind/$file")
old_serial=$(awk '/loaded serial/ {print $NF}' <<< "$old_result")
new_serial=$(awk '/loaded serial/ {print $NF}' <<< "$new_result")
[[ $old_serial =~ ^[0-9]{1,10}$ && $new_serial =~ ^[0-9]{1,10}$ ]]
printf '%s: SOA %s → %s\n' "$zone" "$old_serial" "$new_serial"
if (( 10#$new_serial <= 10#$old_serial )); then
    echo 'Zmieniona strefa wymaga zwiększenia numeru SOA.' >&2
    exit 1
fi
