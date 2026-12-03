#!/bin/bash
set -euo pipefail

if [[ $# != 2 || ! $2 =~ ^[0-9]{1,10}$ ]]; then
    echo 'Użycie: bash sprawdz-bind.sh ADRES_DNS OCZEKIWANY_SOA' >&2
    exit 2
fi

server=$1
expected_serial=$2

check() {
    local name=$1 type=$2 expected=$3 response actual
    response=$(dig "@$server" "$name" "$type" +norecurse +time=2 +tries=2 +noall +comments +answer)
    printf '%s\n' "$response"
    grep -Eq '^;; ->>HEADER<<- .*status: NOERROR,' <<< "$response"
    grep -Eq '^;; flags:.*[[:space:]]aa([[:space:]]|;)' <<< "$response"
    actual=$(awk -v record_type="$type" '$4 == record_type { print record_type == "SOA" ? $7 : $5 }' <<< "$response")
    if [[ $actual != "$expected" ]]; then
        printf 'Błąd %s %s: oczekiwano %s, otrzymano %s\n' "$type" "$name" "$expected" "$actual" >&2
        return 1
    fi
}

check www.garus.lan. A 192.168.60.14
check 14.60.168.192.in-addr.arpa. PTR prod.garus.lan.
check garus.lan. SOA "$expected_serial"
