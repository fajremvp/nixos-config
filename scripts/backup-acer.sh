#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

# Backup manual do Acer Aspire 3 para o HD LUKS2.
# Requer a unidade montada em /mnt/backup-hd.
MOUNT_POINT='/mnt/backup-hd'
EXPECTED_UUID='f2826443-524c-44a0-bdc7-415f538cb477'
REPOSITORY="$MOUNT_POINT/restic-acer-aspire"

SOURCES=(
  "$HOME/Faculdade"
  "$HOME/Dev"
  "$HOME/Important"
  "$HOME/Pictures"
  "$HOME/Work"
  "$HOME/Documents"
  "$HOME/Videos"
  "$HOME/M55"
  "$HOME/Mirror"
  "$HOME/.config"
  "$HOME/.local"
  "$HOME/.bash_history"
  "$HOME/.codex"
)

fail() { printf 'ERRO: %s\n' "$*" >&2; exit 1; }

(( EUID != 0 )) || fail 'Execute como usuário normal, sem sudo.'
command -v restic >/dev/null || fail 'Restic não encontrado no PATH.'
command -v findmnt >/dev/null || fail 'findmnt não encontrado no PATH.'
mountpoint -q "$MOUNT_POINT" || fail "$MOUNT_POINT não está montado. Execute backup-open primeiro."

mounted_uuid="$(findmnt -rn -o UUID --mountpoint "$MOUNT_POINT")" \
  || fail 'Não foi possível identificar o UUID do HD.'
[[ "$mounted_uuid" == "$EXPECTED_UUID" ]] || \
  fail "Unidade inesperada em $MOUNT_POINT (UUID: $mounted_uuid)."

for source in "${SOURCES[@]}"; do
  [[ -d "$source" || -f "$source" ]] || fail "Origem não encontrada ou inválida: $source"
done

if [[ ! -f "$REPOSITORY/config" ]]; then
  [[ ! -e "$REPOSITORY" ]] || \
    fail "Já existe $REPOSITORY, mas não parece ser um repositório Restic."
  printf 'Inicializando repositório em %s...\n' "$REPOSITORY"
  restic --insecure-no-password -r "$REPOSITORY" init
fi

printf '\nIniciando backup das %s origens...\n' "${#SOURCES[@]}"
restic --insecure-no-password -r "$REPOSITORY" \
  backup --tag acer-aspire-manual "${SOURCES[@]}"

printf '\nSnapshots disponíveis:\n'
restic --insecure-no-password -r "$REPOSITORY" snapshots
sync
printf '\nBackup concluído. Após verificar, execute backup-close para desmontar e bloquear o HD.\n'
