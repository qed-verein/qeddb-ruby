{
  description = "QEDDB – Mitgliederverwaltung des QED e.V.";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAllSystems (
        pkgs:
        let
          # Ruby-Umgebung mit allen Gems aus Gemfile.lock.
          # nix/gemset.nix wird mit `nix run .#update` neu erzeugt.
          gems = pkgs.callPackage ./nix/gems.nix { };
        in
        {
          inherit gems;

          default = pkgs.callPackage ./nix/package.nix {
            inherit gems;
            version = self.shortRev or self.dirtyShortRev or "dirty";
          };

          # Nach Änderungen an Gemfile.lock oder yarn.lock: gemset.nix und hashes.json erneuern
          update = pkgs.writeShellApplication {
            name = "update";
            runtimeInputs = with pkgs; [
              bundix
              coreutils
              gnused
              jq
              nix
              prefetch-yarn-deps
              nix-prefetch-git
              # bringt den zu Gemfile.lock passenden Bundler mit
              ruby_4_0
              git
            ];
            text = builtins.readFile ./nix/update.sh;
          };
        }
      );

      # Einbinden mit `imports = [ qeddb.nixosModules.default ];`, Optionen unter services.qeddb
      nixosModules.default =
        { pkgs, lib, ... }:
        {
          imports = [ ./nix/module.nix ];
          services.qeddb.package = lib.mkDefault self.packages.${pkgs.stdenv.hostPlatform.system}.default;
        };

      devShells = forAllSystems (pkgs: {
        default =
          let
            # Alle Gruppen, auch development und test (rubocop, erb_lint, ...)
            gems = self.packages.${pkgs.stdenv.hostPlatform.system}.gems.override {
              groups = [
                "default"
                "development"
                "test"
              ];
            };
          in
          pkgs.mkShell {
            packages = [
              gems.wrappedRuby
              # Binstubs wie rubocop und erb_lint
              gems
              pkgs.nodejs
              pkgs.yarn
              pkgs.mariadb_1011.client
            ];
          };
      });

      checks = forAllSystems (
        pkgs:
        let
          packages = self.packages.${pkgs.stdenv.hostPlatform.system};
          inherit (packages.gems) ruby;
        in
        {
          package = packages.default;

          nixos = pkgs.callPackage ./nix/test.nix { module = self.nixosModules.default; };

          # Die App benutzt den Bundler, den Ruby mitbringt. Verlangt Gemfile.lock (BUNDLED WITH)
          # eine andere Version, würde Bundler zur Laufzeit versuchen, sie nachzuinstallieren.
          bundler-version = pkgs.runCommand "check-bundler-version" { nativeBuildInputs = [ ruby ]; } ''
            ruby -rbundler -e '
              locked = Bundler::LockfileParser.new(Bundler.read_file(ARGV[0])).bundler_version.to_s
              exit if locked == Bundler::VERSION
              abort "Gemfile.lock verlangt Bundler #{locked}, Ruby #{RUBY_VERSION} aus nixpkgs bringt #{Bundler::VERSION} mit."
            ' ${./Gemfile.lock}
            touch $out
          '';

          # Findet ein vergessenes `nix run .#update`, auch bei Gems aus development und test,
          # die im Paket nicht vorkommen
          gemset =
            let
              versions = pkgs.writeText "gemset-versions.json" (
                builtins.toJSON (builtins.mapAttrs (_: gem: gem.version) (import ./nix/gemset.nix))
              );
            in
            pkgs.runCommand "check-gemset" { nativeBuildInputs = [ ruby ]; } ''
              ruby -rbundler -rjson -e '
                specs = Bundler::LockfileParser.new(Bundler.read_file(ARGV[0])).specs
                locked = specs.to_h { |s| [s.name, s.version.to_s] }
                gemset = JSON.parse(File.read(ARGV[1]))
                wrong = (locked.keys | gemset.keys).reject { |n| locked[n] == gemset[n] }
                exit if wrong.empty?
                wrong.each { |n| warn "#{n}: Gemfile.lock #{locked[n].inspect}, gemset.nix #{gemset[n].inspect}" }
                abort "nix/gemset.nix ist veraltet. Abhilfe: `nix run .#update`"
              ' ${./Gemfile.lock} ${versions}
              touch $out
            '';
        }
      );
    };
}
