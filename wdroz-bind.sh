#!/bin/bash
set -euo pipefail

environment=$1
image=$2
tag=$3
server=$4
digest=$5

[[ $image =~ ^[a-z0-9][a-z0-9_-]+/dns_garus$ ]]
[[ $tag =~ ^b[0-9]+-[0-9a-f]{8}$ ]]
[[ $digest =~ ^sha256:[0-9a-f]{64}$ ]]
case "$environment:$server" in
    TEST:192.168.60.13|PROD:192.168.60.14) ;;
    *) echo 'Niezgodny adres środowiska BIND.' >&2; exit 1 ;;
esac
ip -4 -o addr show dev enp0s8 | grep -F " inet $server/24 " >/dev/null

project=garus-bind
if docker container inspect serwer-dns >/dev/null 2>&1; then
    existing=$(docker container inspect --format '{{ index .Config.Labels "com.docker.compose.project" }}' serwer-dns)
    case "$environment:$existing" in
        TEST:garus-dns-manual) project=$existing ;;
        TEST:garus-bind|PROD:garus-bind) ;;
        *) echo "Kontener serwer-dns należy do nieoczekiwanego projektu: $existing" >&2; exit 1 ;;
    esac
fi

export BIND_IMAGE="$image@$digest"
printf 'Wdrożenie %s: tag %s, obraz %s\n' "$environment" "$tag" "$BIND_IMAGE"
docker compose -p "$project" pull
zone_check=$(docker run --rm "$BIND_IMAGE" named-checkzone garus.lan /etc/bind/db.garus.lan)
printf '%s\n' "$zone_check"
serial=$(awk '/loaded serial/ {print $NF}' <<< "$zone_check")
[[ $serial =~ ^[0-9]{1,10}$ ]]
docker compose -p "$project" up -d --pull never

for attempt in {1..5}; do
    if docker run --rm --network host -i "$BIND_IMAGE" bash -s -- "$server" "$serial" < sprawdz-bind.sh; then
        exit 0
    fi
    if (( attempt < 5 )); then sleep 3; fi
done
exit 1
