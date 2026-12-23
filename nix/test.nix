# NixOS-VM-Test für das Modul: lokale MariaDB, Postfix für Mails, nginx mit TLS davor.
# Läuft mit `nix flake check` oder `nix build .#checks.x86_64-linux.nixos`.
{
  testers,
  runCommand,
  writeText,
  openssl,
  module,
}:

let
  # Selbstsigniert, nur für den Test. Ohne HTTPS geht kein Login, weil Rails die Cookies
  # wegen force_ssl als Secure markiert.
  cert = runCommand "qeddb-test-cert" { nativeBuildInputs = [ openssl ]; } ''
    mkdir $out
    openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
      -keyout $out/key.pem -out $out/cert.pem \
      -subj /CN=qeddb.test -addext subjectAltName=DNS:qeddb.test
  '';

  # Rendert die echte Einladungs-Vorlage, wie die App es tut
  typst = writeText "typst-test.rb" ''
    include TypstHelper
    pdf = render_typst_template("invitation.typ", {
      absender: "Absender", name: "Name", orga: "Orga", homepage: "example.org",
      "event.start": "1.1.2027", "event.end": "2.1.2027", "event.ort": "Ort"
    })
    abort "kein PDF" unless pdf.start_with?("%PDF")
  '';
in
testers.runNixOSTest {
  name = "qeddb";

  nodes.machine =
    { pkgs, ... }:
    {
      imports = [ module ];
      virtualisation.memorySize = 2048;

      services.qeddb = {
        enable = true;
        hostName = "qeddb.test";
        # Nur für den Test im Store, sonst nie
        secretKeyBaseFile = writeText "secret-key-base" "test-secret-key-base";
        nginx.enable = true;
        database.grants.leser.accounts = [ "SELECT" ];
      };

      # Ein anderer Dienst, der eine View der QEDDB liest und eine eigene Datenbank hat
      users.users.leser = {
        isSystemUser = true;
        group = "leser";
      };
      users.groups.leser = { };
      services.mysql = {
        ensureDatabases = [ "leser" ];
        ensureUsers = [
          {
            name = "leser";
            ensurePermissions."leser.*" = "ALL PRIVILEGES";
          }
        ];
      };

      services.nginx.virtualHosts."qeddb.test" = {
        forceSSL = true;
        sslCertificate = "${cert}/cert.pem";
        sslCertificateKey = "${cert}/key.pem";
      };
      security.pki.certificateFiles = [ "${cert}/cert.pem" ];
      networking.hosts."127.0.0.1" = [ "qeddb.test" ];

      services.postfix.enable = true;

      environment.systemPackages = [ pkgs.curl ];
    };

  testScript = ''
    import re

    machine.wait_for_unit("qeddb.service")
    machine.wait_for_open_port(3000)
    machine.wait_for_unit("nginx.service")

    # Jede Sitzung hat ihre eigene Cookie-Datei
    session = "admin"

    def curl(args):
        cookies = f"--cookie-jar /tmp/{session} --cookie /tmp/{session}"
        return machine.succeed(f"curl --silent --show-error --fail {cookies} {args}")

    def find(pattern, text):
        m = re.search(pattern, text)
        assert m is not None, f"{pattern} nicht gefunden in:\n{text}"
        return m.group(1)

    def token(path):
        return find(r'name="authenticity_token" value="([^"]+)"', curl(f"https://qeddb.test{path}"))

    with subtest("Schema geladen, aber ohne Seeds"):
        # Rails loggt in Produktion nach stdout, daher nur die letzte Zeile
        out = machine.succeed("qeddb-rails runner 'puts Person.count'")
        assert out.strip().splitlines()[-1] == "0", out

    with subtest("qeddb-rails reicht $ unverändert durch"):
        out = machine.succeed("""qeddb-rails runner 'puts "a ''${UNSET} $$ b"'""")
        assert out.strip().splitlines()[-1] == "a ''${UNSET} $$ b", out

    with subtest("Bootsnap-Cache liegt im CacheDirectory"):
        machine.succeed("test -d /var/cache/qeddb/bootsnap")
        machine.fail("test -e /var/lib/qeddb/tmp/cache/bootsnap")

    with subtest("Login-Seite über nginx"):
        assert "Login" in curl("https://qeddb.test/login")

    with subtest("Assets kommen direkt von nginx"):
        page = curl("https://qeddb.test/login")
        css = find(r'href="(/assets/application-[^"]+\.css)"', page)
        headers = curl(f"--head https://qeddb.test{css}")
        assert "max-age=315360000" in headers, headers

    machine.succeed("qeddb-rails db:seed")

    with subtest("Anmelden"):
        t = token("/login")
        target = curl(
            "--output /dev/null --write-out '%{redirect_url}'"
            f" --data-urlencode authenticity_token={t}"
            " --data account_name=Admin --data password=mypassword"
            " https://qeddb.test/login"
        )
        assert target == "https://qeddb.test/", target
        status = curl("--output /dev/null --write-out '%{http_code}' https://qeddb.test/")
        assert status == "200", status

    with subtest("Mail über Postfix"):
        # Passwort vergessen: nicht angemeldet
        session = "anonym"
        t = token("/password_resets/new")
        curl(
            "--output /dev/null"
            f" --data-urlencode authenticity_token={t} --data account_name=Admin"
            " https://qeddb.test/password_resets"
        )
        # Zustellen kann Postfix ohne Netz nicht, aber angenommen haben muss er die Mail
        machine.wait_until_succeeds(
            "journalctl -u postfix | grep -q 'to=<adminsistrator@email.de>'"
            " || postqueue -p | grep -q adminsistrator@email.de"
        )

    with subtest("Datenbankrechte anderer Dienste"):
        def sql(query):
            return f"runuser -u leser -- mariadb -e '{query}'"

        machine.wait_for_unit("qeddb-grants.service")
        machine.succeed(sql("SELECT * FROM qeddb.accounts"))
        machine.fail(sql("SELECT * FROM qeddb.people"))
        # Rechte, die nicht in der Konfiguration stehen, werden wieder entzogen
        machine.succeed("mariadb -e 'GRANT SELECT ON qeddb.* TO leser@localhost'")
        machine.succeed("mariadb -e 'GRANT SELECT ON qeddb.people TO leser@localhost'")
        # Mit Backslash, wie es manche Werkzeuge schreiben (_ ist in GRANT ein Platzhalter)
        machine.succeed(r"mariadb -e 'GRANT SELECT ON `qed\db`.* TO leser@localhost'")
        machine.succeed(sql("SELECT * FROM qeddb.people"))
        machine.succeed("systemctl restart qeddb-grants.service")
        machine.fail(sql("SELECT * FROM qeddb.people"))
        machine.succeed(sql("SELECT * FROM qeddb.accounts"))
        # Die eigene Datenbank des Dienstes bleibt unberührt
        machine.succeed(sql("CREATE TABLE leser.t (id INT)"))

    with subtest("Typst-PDF"):
        machine.succeed("qeddb-rails runner ${typst}")

    with subtest("Neustart mit vorhandener Datenbank: nur Migrationen, Daten bleiben"):
        machine.systemctl("restart qeddb.service")
        machine.wait_for_unit("qeddb.service")
        machine.wait_for_open_port(3000)
        out = machine.succeed("qeddb-rails runner 'puts Person.count'")
        assert out.strip().splitlines()[-1] == "1", out
  '';
}
