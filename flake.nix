{
  description = "OS as Code - NixOS & Home Manager";

  inputs = {
    # Nixpkgs (Versão Unstable para ter sempre os pacotes mais recentes)
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    # Versões dos nós independentes do Nixpkgs do desktop
    blockchain-nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Home Manager (Sincronizado com a branch do nixpkgs)
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    btc-clients.url = "github:emmanuelrosa/btc-clients-nix";

    freshrssAiSummary = {
      url = "github:fajremvp/xExtension-AiSummary/bb0a383b3ca64403d2679d7d63eab792b34907a6";
      flake = false;
    };
    freshrssDateFormat = {
      url = "github:aledeg/xExtension-DateFormat/594647768a83516d0c8ba05bc3616dcb5def08ea";
      flake = false;
    };
    freshrssYoutubeDuration = {
      url = "github:cevvalkoala/xExtension-YouTubeDuration/57b95bbd27bbf98e49af9b235de869ceda705938";
      flake = false;
    };

    # Adicionar o sops-nix aqui futuramente para os secrets
  };

  outputs = { self, nixpkgs, home-manager, ... }@inputs: {

    nixosConfigurations = {
      acer-aspire = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";

        # Passa as variáveis (inputs) para todos os módulos
        specialArgs = { inherit inputs; };

        modules = [
          ./hosts/acer-aspire/default.nix

          # Integra o Home Manager diretamente na build do sistema
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.extraSpecialArgs = { inherit inputs; };
            # Aponta para o ficheiro do utilizador
            home-manager.users.fajre = import ./users/fajre/home.nix;
          }
        ];
      };
    };
  };
}
