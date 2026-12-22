#!/usr/bin/env bash
set -Eeuo pipefail

LUKS_DEVICE='/dev/disk/by-uuid/9d10064c-7b00-42e7-bda5-92688cf5793a'
MAPPER='/dev/mapper/cryptbackup'
MOUNT_POINT='/mnt/backup-hd'
EXPECTED_UUID='f2826443-524c-44a0-bdc7-415f538cb477'

fail() { printf 'ERRO: %s\n' "$*" >&2; exit 1; }

(( EUID != 0 )) || fail 'Execute como usuário normal, sem sudo.'
[[ ! -L "$MOUNT_POINT" ]] || fail 'O ponto de montagem é um link simbólico.'

if [[ ! -b "$MAPPER" ]]; then
  if mountpoint -q "$MOUNT_POINT"; then
    fail 'O ponto de montagem está ocupado por outra unidade.'
  fi
  printf 'HD de backup já está bloqueado.\n'
  exit 0
fi

cryptsetup_bin="$(command -v cryptsetup)" || fail 'cryptsetup não encontrado.'
[[ -b "$LUKS_DEVICE" ]] || fail 'HD de backup não encontrado.'
mapper_block="$(basename "$(readlink -f "$MAPPER")")"
luks_block="$(basename "$(readlink -f "$LUKS_DEVICE")")"
[[ -e "/sys/class/block/$mapper_block/slaves/$luks_block" ]] ||
  fail 'O mapeamento cryptbackup não pertence ao HD esperado.'
[[ "$(sudo blkid -s UUID -o value "$MAPPER")" == "$EXPECTED_UUID" ]] ||
  fail 'UUID ext4 inesperado.'

if mountpoint -q "$MOUNT_POINT"; then
  [[ "$(findmnt -rn -o MAJ:MIN --mountpoint "$MOUNT_POINT")" == "$(lsblk -dnro MAJ:MIN "$MAPPER")" ]] ||
    fail 'O ponto de montagem está ocupado por outra unidade.'

  sync
  sudo umount "$MOUNT_POINT" ||
    fail 'Não foi possível desmontar. Feche os arquivos e saia do diretório do HD.'
fi

mounted_at="$(lsblk -dnro MOUNTPOINTS "$MAPPER")" || fail 'Não foi possível verificar as montagens do HD.'
[[ -z "$mounted_at" ]] ||
  fail 'O HD ainda está montado em outro local.'

sudo "$cryptsetup_bin" close cryptbackup
printf 'HD de backup desmontado e bloqueado.\n'
