# Nós de Bitcoin e Monero sob demanda

Este runbook documenta a execução manual dos nós completos de Bitcoin e Monero no Acer Aspire 3 (NixOS), reaproveitando o SSD que continha os dados das blockchains no homelab. O SSD ocupa a porta SATA utilizada pelo [HD de backup](./02-backup-disk.md) quando instalado.

A proposta é simples: montar o SSD, iniciar o Tor e o nó necessário, aguardar a sincronização, conectar a carteira local, realizar as operações, encerrar os processos e desmontar. Executar apenas um nó de cada vez (Bitcoin Core e Electrs fazem parte da mesma stack). Não há serviços permanentes, timers ou dependência do boot.

## Dispositivo e configuração

| Item | Valor |
| --- | --- |
| SSD | Samsung 870 EVO, 2 TB, SATA 2,5" |
| Sistema de arquivos | ext4 |
| UUID | `f8ee5a74-b90d-45c2-ac13-d959b398b506` |
| Ponto de montagem | `/mnt/blockchain` |
| Bitcoin Core | `/mnt/blockchain/bitcoin` |
| Monero (LMDB) | `/mnt/blockchain/monero` |
| Electrs 0.12.1 | `/mnt/blockchain/electrs-v012` |
| Estado do Tor | `~/.local/share/blockchain-tor` |
| Comando | `blockchain` |

O SSD contém as blockchains, índices, logs e outros arquivos de estado dos nós, não o sistema operacional nem as carteiras. O sistema e os programas ficam no disco principal. O SSD já contém dados e não deve ser formatado ou reparticionado. Identificar sempre pelo UUID, não pelo nome temporário atribuído pelo kernel.

### Configuração do NixOS

O módulo `users/fajre/features/blockchain.nix` disponibiliza o script `scripts/blockchain.sh` em `~/.local/bin/blockchain` e os quatro arquivos de configuração em `~/.config/blockchain-nodes/`. Os pacotes são dependências do comando, provenientes da entrada `blockchain-nixpkgs` do flake.

Essa entrada é independente do Nixpkgs do desktop, para evitar abrir bancos já migrados com versões mais antigas. As versões iniciais utilizadas foram Bitcoin Core 32.1, Electrs 0.12.1, Monero 0.18.5.4 e Tor 0.4.9.17. Preservar o `flake.lock` e verificar a compatibilidade dos bancos antes de atualizar ou reverter versões dos nós.

As configurações vêm do Git e não devem ser editadas diretamente em `~/.config/blockchain-nodes/`. Não versionar o estado do Tor, arquivos de carteira, cookies RPC ou conteúdo do SSD.

## 1. Montar o SSD

Com o SSD conectado (desligar o notebook antes de trocar unidades SATA internas):

```bash
blockchain mount
findmnt -M /mnt/blockchain
df -h /mnt/blockchain
```

O script verifica a unidade correta e a montagem em leitura e escrita. Não executar os nós com sudo. Se os dados não estiverem acessíveis pelo usuário, conferir as permissões e o UID antes de alterá-los.

## 2. Iniciar o Tor

Em um terminal dedicado:

```bash
blockchain tor
```

Aguardar a mensagem `Bootstrapped 100% (done): Done`. Em outro terminal:

```bash
blockchain tor-check
```

O Tor atua como cliente com SOCKS em `127.0.0.1:9050`. O teste consulta o serviço de verificação do Tor Project através do proxy. Ele confirma que esse acesso usa Tor, mas não é uma auditoria de todo o tráfego dos nós.

## 3. Bitcoin (Bitcoin Core + Electrs)

Com o SSD montado e o Tor ativo, iniciar em outro terminal:

```bash
blockchain bitcoin
```

Em um novo terminal, acompanhar a sincronização:

```bash
watch -n 30 blockchain bitcoin-cli getblockchaininfo
```

Aguardar `initialblockdownload: false`, `blocks` igual a `headers` e conexões funcionais com a rede. Sair do watch com Ctrl+C. Verificar as conexões:

```bash
blockchain bitcoin-cli getnetworkinfo
blockchain bitcoin-cli -netinfo
```

A configuração aceita somente conexões de saída para peers onion, não anuncia um serviço onion e não aceita conexões P2P de entrada. O RPC usa autenticação por cookie, somente em loopback. O nó mantém a blockchain completa e a mempool; não hospeda uma carteira do Bitcoin Core.

Após a sincronização, iniciar o Electrs em outro terminal:

```bash
blockchain electrs
```

O Electrs consulta o Bitcoin Core local e mantém seu próprio índice. Aguardar o fim da indexação até a altura retornada por:

```bash
blockchain bitcoin-cli getblockcount
```

### Conectar o Sparrow

Abrir as configurações de servidor do Sparrow e selecionar o servidor Electrum privado (Private Electrum).

| Item | Valor |
| --- | --- |
| Endereço | `127.0.0.1` |
| Porta | `50001` |
| SSL | Desativado (loopback) |

Testar a conexão e aguardar a sincronização da carteira. Conferir saldo, histórico e altura da rede antes de operar. Não usar um servidor Electrum público como alternativa quando o Electrs estiver desligado. O RPC do Bitcoin Core (`8332`) e as métricas do Electrs (`4224`) não são portas da carteira.

### Encerrar o Bitcoin

1. Fechar o Sparrow.
2. Pressionar Ctrl+C no terminal do Electrs e aguardar o encerramento.
3. Executar:

```bash
blockchain bitcoin-cli stop
```

Aguardar o encerramento completo do Bitcoin Core. Se for usar Monero em seguida, manter o Tor e o SSD ativos.

## 4. Monero

Com Bitcoin Core e Electrs encerrados, o SSD montado e o Tor ativo:

```bash
blockchain monero
```

Aguardar a mensagem de sincronização completa com a rede. No console do próprio daemon:

```text
status
```

O nó aceita RPC somente em loopback e não aceita peers P2P de entrada. A configuração usa o proxy Tor para as conexões de saída configuradas no daemon e para o envio de transações. Não confundir isso com uma garantia de anonimato ou de ausência de consultas DNS externas; a validação do proxy não substitui uma auditoria da rede.

Para conferir o RPC local em outro terminal:

```bash
curl --noproxy '*' -fsS http://127.0.0.1:18081/get_info
```

### Conectar o Feather

Em Settings → Network → Node (Configurações → Rede → Nó):

1. Desmarcar a opção que permite ao Feather gerenciar a lista de nós.
2. Adicionar somente `127.0.0.1:18081` e remover os nós públicos.
3. Garantir que o modo offline esteja desativado.
4. Aguardar a sincronização da carteira e conferir saldo e histórico.

A comunicação da carteira com o nó local não precisa passar pelo Tor. O Tor está entre o daemon e a rede externa, conforme sua configuração. Serviços auxiliares opcionais da carteira, como cotações e atualizações, têm configurações de rede próprias.

Referência: [Conectar o Feather a um nó local](https://docs.featherwallet.org/guides/local-node).

### Encerrar o Monero

Fechar o Feather e, no console do daemon, executar `exit` (ou pressionar Ctrl+C uma vez). Aguardar o encerramento completo antes de iniciar Bitcoin ou desmontar o SSD.

## 5. Encerrar a sessão

Depois de fechar as carteiras e todos os nós, pressionar Ctrl+C no terminal do Tor. Sair de diretórios dentro do SSD e executar:

```bash
cd ~
blockchain unmount
lsblk -f
```

Se a unidade estiver ocupada, identificar e encerrar os programas que a utilizam. Não forçar a desmontagem nem retirar o disco enquanto estiver em uso. Para trocar o SSD pelo HD de backup na porta interna, desligar o notebook completamente.

## 6. Cuidados e recuperação

- A montagem manual evita que a ausência da unidade impeça o boot. Não adicionar o SSD ao fstab ou à configuração de sistemas de arquivos do NixOS.
- Manter o SSD com espaço livre suficiente e acompanhar seu crescimento com `df -h /mnt/blockchain`.
- Interromper sincronizações com encerramento normal quando for necessário liberar recursos do notebook. O progresso persistido nos bancos é reaproveitado na sessão seguinte.
- As RPCs e interfaces do Electrs são exclusivamente locais, sem regras adicionais no firewall ou serviços publicados. Isso não impede o compartilhamento de dados com os peers de saída durante a operação normal do protocolo.
- O SSD não substitui os backups das carteiras. Preservar as chaves e os dados de recuperação de forma independente e segura.
- Em uma nova instalação, preservar o UUID e reaproveitar os dados com versões compatíveis. Caso o UID ou o usuário mude, revisar as permissões e o caminho do estado do Tor antes de iniciar os nós.
- O script ajusta o limite de descritores de arquivos do Electrs para 8192, evitando falhas de consulta ao RocksDB causadas pelo limite padrão do sistema.

## Histórico

Em 30/12/2026, o SSD preservado do homelab foi instalado no Acer Aspire 3, no lugar do HD de backup. O Bitcoin Core foi sincronizado via Tor e o índice do Electrs foi criado. Em 31/12/2026, a sincronização do Monero foi concluída após sessões intercaladas com o uso normal do notebook. A conexão das duas carteiras aos respectivos nós locais foi validada.
