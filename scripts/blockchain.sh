#!/usr/bin/env bash
set -euo pipefail

UUID="f8ee5a74-b90d-45c2-ac13-d959b398b506"
SSD="/dev/disk/by-uuid/$UUID"
MNT="/mnt/blockchain"
CFG="$HOME/.config/blockchain-nodes"

fail() { printf 'Erro: %s\n' "$*" >&2; exit 1; }

(( EUID != 0 )) || fail 'Execute como usuário normal, sem sudo.'

check_disk() {
    [[ ! -L "$MNT" ]] || fail 'O ponto de montagem é um link simbólico.'
    [[ "$(findmnt -rn -o UUID -M "$MNT")" == "$UUID" ]] ||
        fail 'SSD blockchain não montado ou unidade incorreta.'
}

check_rw() {
    check_disk
    if ! findmnt -rn -o OPTIONS -M "$MNT" |
        grep -Eq '(^|,)rw(,|$)'; then
        fail 'SSD montado somente para leitura.'
    fi
}

check_tor() {
    if ! curl -fsS \
        --max-time 60 \
        --proxy socks5h://127.0.0.1:9050 \
        --noproxy "" \
        https://check.torproject.org/api/ip |
        grep -Eq '"IsTor"[[:space:]]*:[[:space:]]*true'; then
        fail 'Conexão Tor não validada.'
    fi
    echo "Conexão Tor validada."
}

case "${1:-}" in
    mount)
        [[ -b "$SSD" ]] || fail 'SSD blockchain não encontrado.'
        [[ ! -L "$MNT" ]] || fail 'O ponto de montagem é um link simbólico.'
        sudo mkdir -p "$MNT"

        if mountpoint -q "$MNT"; then
            check_disk

            if findmnt -rn -o OPTIONS -M "$MNT" |
                grep -Eq '(^|,)rw(,|$)'; then
                echo "SSD já montado."
                exit 0
            fi

            sudo umount "$MNT"
        fi

        mounted_at="$(lsblk -dnro MOUNTPOINTS "$SSD")" ||
            fail 'Não foi possível verificar as montagens do SSD.'
        [[ -z "$mounted_at" ]] ||
            fail 'SSD já montado em outro local.'
        sudo mount -t ext4 -o rw,noatime "$SSD" "$MNT"
        check_rw
        ;;

    unmount)
        check_disk
        sudo umount "$MNT"
        ;;

    tor)
        umask 077
        mkdir -p "$HOME/.local/share/blockchain-tor"
        exec tor -f "$CFG/torrc"
        ;;

    tor-check)
        check_tor
        ;;

    bitcoin)
        check_rw
        check_tor

        exec bitcoind -conf="$CFG/bitcoin.conf" -nosettings
        ;;

    bitcoin-cli)
        check_disk
        shift

        exec bitcoin-cli -conf="$CFG/bitcoin.conf" "$@"
        ;;

    electrs)
        check_rw

        ulimit -Sn 8192

        mkdir -p "$MNT/electrs-v012"

        exec electrs --skip-default-conf-files --conf "$CFG/electrs.toml"
        ;;

    monero)
        check_rw
        check_tor

        exec monerod --config-file "$CFG/monero.conf"
        ;;

    *)
        echo "Uso:"
        echo "  blockchain mount"
        echo "  blockchain unmount"
        echo "  blockchain tor"
        echo "  blockchain tor-check"
        echo "  blockchain bitcoin"
        echo "  blockchain bitcoin-cli <comando>"
        echo "  blockchain electrs"
        echo "  blockchain monero"
        exit 1
        ;;
esac
