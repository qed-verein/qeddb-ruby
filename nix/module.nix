{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.qeddb;
  inherit (lib)
    mkEnableOption
    mkIf
    mkOption
    types
    ;

  # Vom Paket festgelegt, dorthin zeigen dessen log/, tmp/ und storage/
  inherit (cfg.package) stateDir;

  dbLocal = cfg.database.createLocally;

  # IPv6-Adressen brauchen in URLs eckige Klammern
  listenHost =
    if lib.hasInfix ":" cfg.listenAddress then "[${cfg.listenAddress}]" else cfg.listenAddress;

  env = {
    RAILS_ENV = "production";
    RAILS_HTTP_HOST = cfg.hostName;
    RAILS_HTTP_PORT = "443";
    RAILS_HTTP_PROTOCOL = "https";
    RAILS_MAX_THREADS = toString cfg.threads;
    SENDMAIL_PATH = cfg.sendmailPath;
    DB_NAME = cfg.database.name;
    DB_USERNAME = cfg.database.user;
    BOOTSNAP_CACHE_DIR = "/var/cache/qeddb";
  }
  // (
    if dbLocal then
      {
        DB_SOCKET = "/run/mysqld/mysqld.sock";
        # Anmeldung über unix_socket, ein Passwort gibt es nicht
        DB_PASSWORD = "";
      }
    else
      { DB_HOST = cfg.database.host; }
  )
  // cfg.environment;

  credentials = [
    "secret_key_base:${cfg.secretKeyBaseFile}"
  ]
  ++ lib.optional (cfg.database.passwordFile != null) "db_password:${cfg.database.passwordFile}";

  # Liest die Secrets aus den systemd-Credentials in Umgebungsvariablen, die Rails versteht
  launcher = pkgs.writeShellScript "qeddb-launcher" ''
    set -euo pipefail
    SECRET_KEY_BASE="$(< "$CREDENTIALS_DIRECTORY/secret_key_base")"
    export SECRET_KEY_BASE
    if [[ -e "$CREDENTIALS_DIRECTORY/db_password" ]]; then
      DB_PASSWORD="$(< "$CREDENTIALS_DIRECTORY/db_password")"
      export DB_PASSWORD
    fi
    exec "$@"
  '';

  # Lädt beim ersten Start das Schema, danach nur noch Migrationen. Absichtlich nicht
  # db:prepare: das würde auf einer leeren Datenbank db/seeds.rb ausführen und damit den
  # Benutzer "Admin" mit bekanntem Passwort anlegen.
  migrate = pkgs.writeText "qeddb-migrate.rb" ''
    Rails.application.load_tasks
    if ActiveRecord::Base.connection.data_source_exists?("schema_migrations")
      Rake::Task["db:migrate"].invoke
    else
      Rake::Task["db:schema:load"].invoke
    end
  '';

  # Setzt die Rechte aus database.grants. Entzieht zuerst alle bisherigen Rechte an der
  # Datenbank, damit aus der Konfiguration entfernte auch wirklich verschwinden. Rechte an
  # anderen Datenbanken bleiben unberührt.
  applyGrants =
    let
      db = cfg.database.name;
      grantStatements = lib.concatLists (
        lib.mapAttrsToList (
          user: tables:
          lib.mapAttrsToList (
            table: privileges:
            "GRANT ${lib.concatStringsSep ", " privileges} ON `${db}`.`${table}` TO '${user}'@'localhost';"
          ) tables
        ) cfg.database.grants
      );
      # Erzeugt die nötigen REVOKEs: ein REVOKE ohne vorhandenes Recht wäre ein Fehler
      findRevokes = pkgs.writeText "qeddb-find-revokes.sql" (
        lib.concatMapStrings (user: ''
          SELECT CONCAT("REVOKE ALL PRIVILEGES ON `", Db, "`.* FROM '${user}'@'localhost';")
            FROM mysql.db
            WHERE User = "${user}" AND Host = "localhost" AND REPLACE(Db, "\\", "") = "${db}";
          SELECT CONCAT("REVOKE ALL PRIVILEGES ON `", Db, "`.`", Table_name, "` FROM '${user}'@'localhost';")
            FROM mysql.tables_priv
            WHERE User = "${user}" AND Host = "localhost" AND Db = "${db}";
        '') (lib.attrNames cfg.database.grants)
      );
      grants = pkgs.writeText "qeddb-grants.sql" (lib.concatLines grantStatements);
      mariadb = "${lib.getExe' config.services.mysql.package "mariadb"} --batch --raw --skip-column-names";
    in
    pkgs.writeShellScript "qeddb-apply-grants" ''
      set -euo pipefail
      revokes="$(${mariadb} < ${findRevokes})"
      { printf '%s\n' "$revokes"; cat ${grants}; } | ${mariadb}
    '';

  # Für Admin-Aufgaben: `qeddb-rails console`, `qeddb-rails runner ...` usw. laufen als
  # Benutzer qeddb mit derselben Umgebung und denselben Secrets wie der Dienst.
  cli = pkgs.writeShellScriptBin "qeddb-rails" ''
    if [[ -t 0 && -t 1 ]]; then io=--pty; else io=--pipe; fi
    # --expand-environment=no: sonst ersetzt systemd $ in den Argumenten, z.B. bei `runner`
    exec ${config.systemd.package}/bin/systemd-run \
      --quiet --wait --collect --service-type=exec --expand-environment=no "$io" \
      --uid=qeddb --gid=qeddb \
      --working-directory=${stateDir} \
      ${lib.concatMapStringsSep " " (c: "-p LoadCredential=${lib.escapeShellArg c}") credentials} \
      ${
        lib.concatStringsSep " " (
          lib.mapAttrsToList (n: v: "--setenv=${lib.escapeShellArg "${n}=${v}"}") env
        )
      } \
      ${launcher} ${lib.getExe cfg.package} "$@"
  '';
in
{
  options.services.qeddb = {
    enable = mkEnableOption "QEDDB, die Mitgliederverwaltung des QED e.V.";

    package = mkOption {
      type = types.package;
      description = "Das QEDDB-Paket. Wird vom Flake gesetzt.";
    };

    hostName = mkOption {
      type = types.str;
      example = "qeddb.example.org";
      description = ''
        Öffentlicher Hostname, z.B. für Links in E-Mails. Die App geht davon aus, dass sie
        per HTTPS erreichbar ist (config.assume_ssl/force_ssl), TLS muss also ein
        Reverse-Proxy davor übernehmen.
      '';
    };

    listenAddress = mkOption {
      type = types.str;
      default = "127.0.0.1";
      description = "Adresse, auf der Puma lauscht.";
    };

    port = mkOption {
      type = types.port;
      default = 3000;
      description = "Port, auf dem Puma lauscht.";
    };

    threads = mkOption {
      type = types.ints.positive;
      default = 3;
      description = "Anzahl der Puma-Threads (RAILS_MAX_THREADS).";
    };

    secretKeyBaseFile = mkOption {
      type = types.path;
      example = "/run/secrets/qeddb-secret-key-base";
      description = ''
        Datei mit dem secret_key_base von Rails, z.B. erzeugt mit `openssl rand -hex 64`.
        Sollte nicht im Nix-Store liegen. Wird über systemd-Credentials gelesen, darf also
        root gehören.
      '';
    };

    sendmailPath = mkOption {
      type = types.str;
      default = "/run/wrappers/bin/sendmail";
      description = ''
        Pfad zu sendmail, über das die App E-Mails verschickt. Den stellt ein Mailserver wie
        Postfix oder msmtp (`programs.msmtp.setSendmail`) bereit.
      '';
    };

    environment = mkOption {
      type = types.attrsOf types.str;
      default = { };
      example = {
        QED_ADDRESS = "Musterstraße 1, 12345 Musterstadt";
        QEDDB_ADMIN_EMAIL = "admin@example.org";
      };
      description = ''
        Weitere Umgebungsvariablen für die App, siehe config/application.rb. Landen im
        Nix-Store, also keine Secrets.
      '';
    };

    database = {
      createLocally = mkOption {
        type = types.bool;
        default = true;
        description = ''
          Lokale MariaDB einrichten, mit Datenbank und Benutzer. Die App meldet sich über den
          Unix-Socket an, ohne Passwort. Andere Dienste auf demselben Rechner können die
          MariaDB mitbenutzen, für Zugriff auf die Datenbank der QEDDB siehe `grants`.
        '';
      };

      name = mkOption {
        type = types.str;
        default = "qeddb";
        description = "Name der Datenbank.";
      };

      user = mkOption {
        type = types.str;
        default = "qeddb";
        description = ''
          Datenbankbenutzer. Bei `createLocally` muss er "qeddb" heißen, weil die
          unix_socket-Anmeldung den Systembenutzer des Dienstes prüft.
        '';
      };

      host = mkOption {
        type = types.str;
        default = "localhost";
        description = "Datenbankserver, wenn `createLocally` aus ist.";
      };

      passwordFile = mkOption {
        type = types.nullOr types.path;
        default = null;
        description = "Datei mit dem Datenbankpasswort, wenn `createLocally` aus ist.";
      };

      grants = mkOption {
        type = types.attrsOf (types.attrsOf (types.nonEmptyListOf types.str));
        default = { };
        example = {
          mailservice.all_subscriptions = [ "SELECT" ];
        };
        description = ''
          Zugriff anderer lokaler Dienste auf die Datenbank der QEDDB, als
          `<Benutzer>.<Tabelle oder View> = [ <Rechte> ]`. Nur mit `createLocally`.

          Die Benutzer werden angelegt und melden sich über den Unix-Socket an, müssen also wie
          der Systembenutzer des Dienstes heißen. Dienste sollten nur lesen, und nur Views.

          Rechte werden erst nach den Migrationen gesetzt, vorher gibt es die Views nicht. Für
          die genannten Benutzer ist die Liste vollständig: alle anderen Rechte an dieser
          Datenbank werden entzogen. Um einem Dienst den Zugriff ganz zu nehmen, erst
          `<Benutzer> = { }` setzen und ausrollen, bevor der Eintrag gelöscht wird.
        '';
      };
    };

    nginx.enable = mkEnableOption ''
      einen nginx-vHost für `hostName`. TLS (forceSSL, enableACME, ...) wird wie üblich über
      `services.nginx.virtualHosts.<hostName>` eingestellt
    '';
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = dbLocal -> cfg.database.user == "qeddb";
        message = "services.qeddb.database.user muss bei createLocally \"qeddb\" sein.";
      }
      {
        assertion = dbLocal -> cfg.database.passwordFile == null;
        message = "services.qeddb.database.passwordFile wird bei createLocally nicht gebraucht.";
      }
      {
        # Sonst würde die App das Standardpasswort aus config/database.yml probieren
        assertion = dbLocal || cfg.database.passwordFile != null || cfg.environment ? DB_PASSWORD;
        message = "services.qeddb.database.passwordFile muss ohne createLocally gesetzt sein.";
      }
      {
        assertion = cfg.database.grants != { } -> dbLocal;
        message = "services.qeddb.database.grants geht nur mit createLocally.";
      }
      {
        # Deren Rechte würden sonst entzogen
        assertion =
          lib.intersectLists (lib.attrNames cfg.database.grants) [
            cfg.database.user
            config.services.mysql.user
            "root"
          ] == [ ];
        message = "services.qeddb.database.grants ist nur für andere Dienste, nicht für die QEDDB selbst oder Datenbankadmins.";
      }
      {
        assertion = lib.hasPrefix "/var/lib/" stateDir;
        message = "Das stateDir des QEDDB-Pakets muss unter /var/lib liegen (systemd StateDirectory).";
      }
    ];

    users.users.qeddb = {
      isSystemUser = true;
      group = "qeddb";
      home = stateDir;
    };
    users.groups.qeddb = { };

    services.mysql = mkIf dbLocal {
      enable = true;
      # Feste Release-Serie, damit ein Update von nixpkgs nicht nebenbei die Datenbank auf eine
      # neue Hauptversion hebt. Gleiche Serie wie in docker-compose.yaml.
      package = lib.mkDefault pkgs.mariadb_1011;
      ensureDatabases = [ cfg.database.name ];
      ensureUsers = [
        {
          name = cfg.database.user;
          ensurePermissions."${cfg.database.name}.*" = "ALL PRIVILEGES";
        }
      ]
      # Ohne Rechte: die setzt qeddb-grants.service, sobald es die Views gibt
      ++ map (name: { inherit name; }) (lib.attrNames cfg.database.grants);
    };

    environment.systemPackages = [ cli ];

    # Lösche unbenutzte Dateien im Bootsnap Cache nach 30 Tagen.
    systemd.tmpfiles.settings.qeddb."/var/cache/qeddb".e.age = "30d";

    systemd.services.qeddb = {
      description = "QEDDB";
      wantedBy = [ "multi-user.target" ];
      after = [
        "network.target"
      ]
      ++ lib.optional dbLocal "mysql.service"
      # Legt das maildrop-Verzeichnis an, das in ReadWritePaths steht. Fehlt es, startet systemd
      # den Dienst nicht.
      ++ lib.optional config.services.postfix.enable "postfix-setup.service";
      wants = lib.optional config.services.postfix.enable "postfix-setup.service";
      requires = lib.optional dbLocal "mysql.service";
      environment = env;

      serviceConfig = {
        Type = "exec";
        User = "qeddb";
        Group = "qeddb";
        LoadCredential = credentials;

        StateDirectory = lib.removePrefix "/var/lib/" stateDir;
        # Gruppe qeddb darf z.B. Logs lesen, alle anderen nichts
        StateDirectoryMode = "0750";
        RuntimeDirectory = "qeddb";
        # Für Bootsnap cache
        CacheDirectory = "qeddb";
        CacheDirectoryMode = "0750";
        WorkingDirectory = stateDir;
        # log/, tmp/ und storage/ im Paket zeigen hierhin
        ExecStartPre = [
          "${pkgs.coreutils}/bin/mkdir -p ${stateDir}/log ${stateDir}/tmp ${stateDir}/storage"
          "${launcher} ${cfg.package}/bin/qeddb-rails runner ${migrate}"
        ];
        ExecStart = lib.concatStringsSep " " [
          "${launcher} ${cfg.package}/bin/qeddb-rails server"
          "--binding ${cfg.listenAddress} --port ${toString cfg.port}"
          # Standard wäre tmp/pids, eine nach Absturz liegengebliebene Datei würde den Start
          # verhindern
          "--pid /run/qeddb/server.pid"
        ];
        Restart = "on-failure";
        # Migrationen können dauern
        TimeoutStartSec = "10min";

        # Härtung. SystemCallFilter u.a. schalten NoNewPrivileges ein, ein setgid-sendmail
        # bekommt seine Gruppe dann nicht. Für Postfix hat der Dienst die Gruppe deshalb selbst
        # (s.u.), msmtp braucht keine.
        # Kein MemoryDenyWriteExecute: verträgt sich nicht mit YJIT.
        NoNewPrivileges = true;
        SupplementaryGroups = lib.optional config.services.postfix.enable config.services.postfix.setgidGroup;
        ReadWritePaths = lib.optional config.services.postfix.enable "/var/lib/postfix/queue/maildrop";
        UMask = "0027";
        PrivateTmp = true;
        PrivateDevices = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectKernelLogs = true;
        ProtectControlGroups = true;
        ProtectClock = true;
        ProtectHostname = true;
        ProtectProc = "invisible";
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictAddressFamilies = [
          "AF_UNIX"
          "AF_INET"
          "AF_INET6"
          # getifaddrs(), z.B. in Postfix' sendmail
          "AF_NETLINK"
        ];
        LockPersonality = true;
        SystemCallArchitectures = "native";
        SystemCallFilter = [ "@system-service" ];
        CapabilityBoundingSet = "";
      };
    };

    systemd.services.qeddb-grants = mkIf (cfg.database.grants != { }) {
      description = "Datenbankrechte anderer Dienste an der QEDDB";
      wantedBy = [
        "multi-user.target"
        "qeddb.service"
      ];
      # Die QEDDB gilt erst nach ExecStartPre als gestartet, also nach den Migrationen
      after = [ "qeddb.service" ];
      requires = [ "qeddb.service" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        User = config.services.mysql.user;
        Group = config.services.mysql.group;
        ExecStart = applyGrants;
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        RestrictAddressFamilies = [ "AF_UNIX" ];
        CapabilityBoundingSet = "";
      };
    };

    services.nginx = mkIf cfg.nginx.enable {
      enable = true;
      recommendedProxySettings = lib.mkDefault true;
      virtualHosts.${cfg.hostName} = {
        # Kompilierte Assets direkt aus dem Store, ohne Umweg über Puma
        locations."/assets/" = {
          root = "${cfg.package}/share/qeddb/public";
          extraConfig = ''
            expires max;
            add_header Cache-Control public;
          '';
        };
        locations."/".proxyPass = "http://${listenHost}:${toString cfg.port}";
      };
    };
  };
}
