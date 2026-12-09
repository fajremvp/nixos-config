# Backup externo manual (LUKS2 + Restic)

Este runbook documenta o backup manual do Acer Aspire 3 (NixOS) em um HD Western Digital de 1 TB, criptografado com LUKS2 e formatado em ext4. O disco era interno, mas passará a ser utilizado por USB.

A proposta é simples: conectar, desbloquear, montar, executar o backup, validar quando necessário, desmontar e desconectar. Não há timers, monitoramentos ou serviços permanentes.

## Dispositivo e repositório

| Item | Valor |
| --- | --- |
| HD | Western Digital Blue `WDC WD10SPZX-21Z10T0`, 1 TB, SATA 2,5", 5.400 RPM, SMR |
| Criptografia | LUKS2 |
| UUID da partição LUKS | `9d10064c-7b00-42e7-bda5-92688cf5793a` |
| Volume desbloqueado | `/dev/mapper/cryptbackup` |
| Sistema de arquivos | ext4 |
| UUID do ext4 | `f2826443-524c-44a0-bdc7-415f538cb477` |
| Ponto de montagem | `/mnt/backup-hd` |
| Repositório Restic | `/mnt/backup-hd/restic-acer-aspire` |
| Script de backup | `~/.local/bin/backup-acer` |

Não presumir que a partição continuará sendo `/dev/sda1` após a migração para USB: a identificação do disco pelo kernel pode mudar. Utilizar sempre o UUID.

O HD já está particionado, criptografado e contém dados. **Não executar `luksFormat`, `mkfs`, `parted mklabel` ou qualquer comando de formatação.** O procedimento de reutilização por USB não exige apagar o conteúdo existente.

### Configuração do NixOS

A configuração anterior, em `hosts/acer-aspire/default.nix`, incluía `boot.initrd.secrets`, `boot.initrd.luks.devices."cryptbackup"` e `fileSystems."/mnt/backup-hd"`. Esses blocos foram removidos e a inicialização sem o disco desbloqueado foi confirmada em 09/12/2026. O LUKS da raiz do sistema (`cryptroot`) é independente e deve continuar configurado normalmente.

O Restic deve estar disponível no `PATH`, instalado pelo `home.packages` do Home Manager ou de outra forma. O script local é manual; é recomendável manter uma cópia versionada em `scripts/backup-acer.sh` e reinstalá-lo após uma reinstalação do NixOS:

```bash
install -Dm700 scripts/backup-acer.sh ~/.local/bin/backup-acer
```

## 1. Conectar, desbloquear e montar

Conectar o HD por USB (ou mantê-lo internamente durante os testes) e verificar se o dispositivo correto foi reconhecido:

```bash
lsblk -o NAME,MODEL,SIZE,TYPE,FSTYPE,MOUNTPOINTS
ls -l /dev/disk/by-uuid/9d10064c-7b00-42e7-bda5-92688cf5793a
```

Desbloquear **interativamente**, digitando a senha do LUKS quando solicitada:

```bash
sudo cryptsetup open \
  /dev/disk/by-uuid/9d10064c-7b00-42e7-bda5-92688cf5793a \
  cryptbackup
```

Montar e verificar o volume:

```bash
sudo mkdir -p /mnt/backup-hd
sudo mount -t ext4 /dev/mapper/cryptbackup /mnt/backup-hd

findmnt -M /mnt/backup-hd
findmnt -rn -o UUID --mountpoint /mnt/backup-hd
```

O UUID exibido pelo último comando deve ser **`f2826443-524c-44a0-bdc7-415f538cb477`**. Não execute o backup se o disco montado não for o esperado. O script `backup-acer` também faz essa verificação.

## 2. Executar o backup

```bash
backup-acer
```

O script executa o Restic como usuário normal, exige as pastas presentes e a unidade correta montada, salva snapshots com a tag `acer-aspire-manual`, reutiliza os dados já existentes e não exclui snapshots anteriores. Não é necessário rodar com `sudo`.

O repositório foi inicializado com `--insecure-no-password`. Como não há senha própria do Restic, **a proteção contra acesso não autorizado depende do LUKS2 enquanto o disco estiver bloqueado**. Qualquer pessoa com acesso aos arquivos do repositório enquanto o volume estiver aberto poderá lê-lo com a opção sem senha. Por isso, desmontar e bloquear a unidade após o uso é importante.

**Observação sobre links simbólicos:** o Restic registra links simbólicos, mas não faz backup automático do conteúdo do destino fora das pastas selecionadas. Arquivos importantes que precisam ser preservados devem existir efetivamente dentro das pastas incluídas ou ser exportados para elas.

**Aplicações com bancos de dados ativos:** arquivos SQLite ou outros bancos em uso podem exigir exportação ou snapshot consistente antes da execução. Confirmar a existência de cópias recuperáveis dos dados importantes de aplicações, além dos arquivos pessoais.

## 3. Consultar e validar

Listar snapshots:

```bash
restic --insecure-no-password \
  -r /mnt/backup-hd/restic-acer-aspire \
  snapshots
```

Verificar a integridade do repositório e ler integralmente os dados armazenados (fazer periodicamente, não é obrigatório a cada backup):

```bash
restic --insecure-no-password \
  -r /mnt/backup-hd/restic-acer-aspire \
  check --read-data
```

Testar uma restauração isolada, sem alterar a pasta original:

```bash
RESTORE_DIR="$(mktemp -d)"

restic --insecure-no-password \
  -r /mnt/backup-hd/restic-acer-aspire \
  restore "latest:$HOME/Dev" \
  --target "$RESTORE_DIR"

diff -qr "$HOME/Dev" "$RESTORE_DIR"
```

Uma saída vazia do `diff` significa que ele não detectou diferenças nos arquivos comparados. Para outros diretórios, adapte o caminho após `latest:` e confira o conteúdo recuperado. O diretório temporário de teste pode ser removido depois de examinado.

**Primeira validação (09/12/2026):** snapshot `ccde7f58` criado com 97.837 arquivos de nove pastas (30,123 GiB lógicos; 26,968 GiB gravados no repositório). `restic check --read-data` verificou 1.625 pacotes sem erros.

## 4. Desmontar, bloquear e desconectar

Após terminar todos os comandos que utilizem o HD, sair de quaisquer diretórios dentro de `/mnt/backup-hd` e executar:

```bash
sync
sudo umount /mnt/backup-hd
sudo cryptsetup close cryptbackup
```

Confirmar que o volume foi fechado:

```bash
lsblk -o NAME,MODEL,SIZE,TYPE,FSTYPE,MOUNTPOINTS
```

Apenas depois desconectar o cabo USB. Se `umount` acusar dispositivo ocupado, localizar o processo responsável e encerrar o uso normalmente; não desconectar à força.

## 5. Recuperação em outra instalação

Em um NixOS ou Linux novo com `cryptsetup` e `restic` instalados:

1. Conectar o HD, identificá-lo pelo UUID e desbloquear usando a **senha LUKS**.
2. Montar `/dev/mapper/cryptbackup` em `/mnt/backup-hd`.
3. Verificar o UUID do ext4.
4. Listar snapshots e restaurar os arquivos necessários para um **diretório separado**, antes de sobrescrever dados existentes.

Exemplo de restauração completa do snapshot mais recente para um diretório temporário:

```bash
RESTORE_DIR="$(mktemp -d)"
restic --insecure-no-password \
  -r /mnt/backup-hd/restic-acer-aspire \
  restore latest --target "$RESTORE_DIR"
```

O conteúdo restaurado pode reproduzir a árvore de caminhos originais sob o destino. Verificar os arquivos antes de copiá-los para a nova instalação.

## 6. Cuidados e limitações

- **Senha e cabeçalho LUKS:** manter a senha recuperável e uma cópia protegida do cabeçalho LUKS fora do próprio HD. Se necessário, o cabeçalho pode ser exportado com `cryptsetup luksHeaderBackup`, após confirmar o dispositivo correto. O backup do cabeçalho deve ser tratado como informação sensível.
- **Keyfile legado:** o antigo `/etc/secrets/cryptbackup.key` não é mais necessário para desbloqueio durante o boot. Remover esse arquivo ou revogar seu keyslot é uma decisão posterior, somente após confirmar acesso por senha e ter uma forma independente de recuperação. Não executar alterações destrutivas nos keyslots sem um backup verificado.
- **Cópia fora do local:** este HD externo, sozinho, não protege contra a perda conjunta do notebook e da unidade. Preservar uma segunda cópia independente dos dados insubstituíveis, em outro local físico, quando possível.
- **Checkpoints históricos:** o disco também contém [checkpoints](https://github.com/fajremvp/homelab/blob/main/scripts/dr-checkpoint.sh) antigos do homelab. Eles não são apagados nem gerenciados pelo script Restic. Não excluí-los antes de decidir quais registros históricos precisam ser mantidos em outra unidade.
- **Retenção:** o script atual não executa `restic forget` nem `restic prune`. A retenção de snapshots pode ser definida depois, de acordo com o espaço e a frequência dos backups; não há necessidade de introduzi-la antes de observar o uso real.

## Histórico

O procedimento anterior de instalação como disco SATA interno, com desbloqueio via keyfile no initrd e montagem declarativa pelo NixOS, está preservado no histórico Git deste repositório. Este runbook descreve somente o uso atual como unidade de backup manual, sem dependência do boot.
