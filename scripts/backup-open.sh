#!/usr/bin/env bash
set -Eeuo pipefail

LUKS_DEVICE='/dev/disk/by-uuid/9d10064c-7b00-42e7-bda5-92688cf5793a'
MAPPER='/dev/mapper/cryptbackup'
MOUNT_POINT='/mnt/backup-hd'
EXPECTED_UUID='f2826443-524c-44a0-bdc7-415f538cb477'

fail() { printf 'ERRO: %s\n' "$*" >&2; exit 1; }

(( EUID != 0 )) || fail 'Execute como usuário normal, sem sudo.'
[[ -b "$LUKS_DEVICE" ]] || fail 'HD de backup não encontrado.'
[[ ! -L "$MOUNT_POINT" ]] || fail 'O ponto de montagem é um link simbólico.'

cryptsetup_bin="$(command -v cryptsetup)" || fail 'cryptsetup não encontrado.'
opened_here=0
cleanup() {
  local status=$?
  if (( status != 0 && opened_here == 1 )); then
    sudo "$cryptsetup_bin" close cryptbackup ||
      printf 'Não foi possível fechar o volume; verifique com lsblk.\n' >&2
  fi
}
trap cleanup EXIT

# Nunca abrir outro volume por cima de um ponto de montagem ocupado.
if mountpoint -q "$MOUNT_POINT" && [[ ! -b "$MAPPER" ]]; then
  fail 'O ponto de montagem está ocupado por outra unidade.'
fi

if [[ ! -b "$MAPPER" ]]; then
  sudo "$cryptsetup_bin" open --type luks "$LUKS_DEVICE" cryptbackup
  opened_here=1
fi

mapper_block="$(basename "$(readlink -f "$MAPPER")")"
luks_block="$(basename "$(readlink -f "$LUKS_DEVICE")")"
[[ -e "/sys/class/block/$mapper_block/slaves/$luks_block" ]] ||
  fail 'O mapeamento cryptbackup não pertence ao HD esperado.'
[[ "$(sudo blkid -s UUID -o value "$MAPPER")" == "$EXPECTED_UUID" ]] ||
  fail 'UUID ext4 inesperado.'

if mountpoint -q "$MOUNT_POINT"; then
  [[ "$(findmnt -rn -o MAJ:MIN --mountpoint "$MOUNT_POINT")" == "$(lsblk -dnro MAJ:MIN "$MAPPER")" ]] ||
    fail 'O ponto de montagem está ocupado por outra unidade.'
  printf 'HD de backup já está montado em %s.\n' "$MOUNT_POINT"
  exit 0
fi

mounted_at="$(lsblk -dnro MOUNTPOINTS "$MAPPER")" || fail 'Não foi possível verificar as montagens do HD.'
[[ -z "$mounted_at" ]] ||
  fail 'O HD já está montado em outro local.'

sudo mkdir -p "$MOUNT_POINT"
sudo mount -t ext4 -o noatime "$MAPPER" "$MOUNT_POINT"
printf 'HD de backup desbloqueado e montado em %s.\n' "$MOUNT_POINT"
