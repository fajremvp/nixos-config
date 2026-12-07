{ pkgs, lib, inputs, ... }:

let
  buildExtension =
    pkgs.freshrss-extensions.buildFreshRssExtension;
in
{
  services.freshrss = {
    enable = true;

    baseUrl = "http://127.0.0.1:8181";
    virtualHost = "127.0.0.1";
    webserver = "nginx";

    authType = "form";
    defaultUser = "fajre";
    passwordFile = "/var/lib/freshrss/admin-password";

    database.type = "sqlite";
    dataDir = "/var/lib/freshrss";
    language = "en";

    extensions = [
      (buildExtension {
        FreshRssExtUniqueId = "AiSummary";
        pname = "ai-summary";
        version = "1.1.0";
        src = inputs.freshrssAiSummary;
      })

      (buildExtension {
        FreshRssExtUniqueId = "DateFormat";
        pname = "date-format";
        version = "0.2.2";
        src = inputs.freshrssDateFormat;
      })

      (buildExtension {
        FreshRssExtUniqueId = "YouTubeDuration";
        pname = "youtube-duration";
        version = "2.1.0";
        src = inputs.freshrssYoutubeDuration;
      })

      pkgs.freshrss-extensions.youtube
    ];
  };

  # Acesso exclusivamente local
  services.nginx.virtualHosts."127.0.0.1" = {
    listen = [
      {
        addr = "127.0.0.1";
        port = 8181;
      }
    ];

    # Permite transmitir resumos de IA sem buffering
    locations."~ ^.+?\\.php(/.*)?$".extraConfig = ''
      fastcgi_buffering off;
      fastcgi_read_timeout 300s;
    '';
  };

  # Dependências para obter transcrições do YouTube
  services.phpfpm.pools.freshrss = {
    phpEnv.PATH = lib.makeBinPath [
      pkgs.yt-dlp
      pkgs.deno
      pkgs.coreutils
    ];

    phpOptions = {
      "max_execution_time" = 300;
    };
  };

  # Gera uma senha apenas na primeira inicialização
  systemd.services.freshrss-config.preStart = ''
    if [ ! -s /var/lib/freshrss/admin-password ]; then
      umask 077
      ${pkgs.openssl}/bin/openssl rand -hex 24 \
        > /var/lib/freshrss/admin-password
    fi
  '';

  # Atualização duas vezes por hora
  systemd.services.freshrss-updater.startAt =
    lib.mkForce "*-*-* *:07,37:00";

  # Recupera uma execução perdida enquanto o computador estava desligado
  systemd.timers.freshrss-updater.timerConfig.Persistent = true;
}
