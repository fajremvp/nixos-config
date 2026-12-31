{ pkgs, lib, inputs, ... }:

let
  # Não usar as versões antigas do nixpkgs principal para abrir os bancos
  nodePkgs = inputs.blockchain-nixpkgs.legacyPackages.${pkgs.stdenv.hostPlatform.system};

  blockchain = pkgs.writeShellApplication {
    name = "blockchain";
    runtimeInputs = [
      nodePkgs.bitcoind
      nodePkgs.electrs
      nodePkgs.monero-cli
      nodePkgs.tor
      pkgs.coreutils
      pkgs.util-linux
      pkgs.gnugrep
      pkgs.curl
    ];
    text = lib.removePrefix "#!/usr/bin/env bash\n" (builtins.readFile ../../../scripts/blockchain.sh);
  };
in
{
  # Reavaliar explicitamente a compatibilidade do banco antes de atualizar o Electrs
  assertions = [
    {
      assertion = nodePkgs.electrs.version == "0.12.1";
      message = "O índice electrs-v012 foi criado pelo Electrs 0.12.1. Confirme a compatibilidade antes de alterar esta versão.";
    }
    {
      assertion = lib.versionAtLeast nodePkgs.bitcoind.version "32.1"
        && lib.versionAtLeast nodePkgs.monero-cli.version "0.18.5.4"
        && lib.versionAtLeast nodePkgs.tor.version "0.4.9.17";
      message = "Os pacotes de blockchain não podem ser anteriores às versões validadas.";
    }
  ];

  # Mesmo caminho dos scripts de backup; nenhum serviço iniciado no boot
  home.file.".local/bin/blockchain" = {
    source = "${blockchain}/bin/blockchain";
    executable = true;
  };

  xdg.configFile = {
    "blockchain-nodes/bitcoin.conf".source = ./blockchain/bitcoin.conf;
    "blockchain-nodes/monero.conf".source = ./blockchain/monero.conf;
    "blockchain-nodes/electrs.toml".source = ./blockchain/electrs.toml;
    "blockchain-nodes/torrc".source = ./blockchain/torrc;
  };
}
