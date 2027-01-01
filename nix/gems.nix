{
  lib,
  bundlerEnv,
  buildRubyGem,
  defaultGemConfig,
  ruby_4_0,
  rustPlatform,
  cargo,
  rustc,
  pkg-config,
  openssl,
  groups ? [ "default" ],
}:

let
  # Wird mit `nix run .#update` erzeugt
  hashes = lib.importJSON ./hashes.json;
in
bundlerEnv {
  name = "qeddb-gems";
  ruby = ruby_4_0;

  gemfile = ../Gemfile;
  lockfile = ../Gemfile.lock;
  gemset = ./gemset.nix;
  inherit groups;
  # Wird vom Paket für BUNDLE_ONLY gebraucht, damit Bundler genau die gebauten Gruppen erwartet
  passthru = { inherit groups; };

  gemConfig = defaultGemConfig // {
    # typst ist eine Rust-Extension (rb_sys). Gebaut wird aus dem Source-Gem, daher
    # muss Gemfile.lock die Plattform "ruby" enthalten. Den hash aktualisiert
    # `nix run .#update`.
    typst = attrs: {
      cargoDeps = rustPlatform.fetchCargoVendor {
        inherit (buildRubyGem { inherit (attrs) gemName version source; })
          name
          src
          unpackPhase
          nativeBuildInputs
          ;
        inherit (hashes.typst) hash;
      };
      dontBuild = false;
      nativeBuildInputs = [
        cargo
        rustc
        rustPlatform.cargoSetupHook
        rustPlatform.bindgenHook
        pkg-config
      ];
      # für openssl-sys (Rust-Abhängigkeit von typst)
      buildInputs = [ openssl ];
      preInstall = ''
        export CARGO_HOME="$PWD/../.cargo/"
      '';
      # Versicherung dagegen, dass wir versehentlich den rust compiler als runtime dependency
      # erkennen.
      disallowedReferences = [ rustc.unwrapped ];
      # Nix würde den rust compiler fälschlich als runtime dependency erkennen, wenn
      # wir diese Datei behalten.
      postInstall = ''
        find $out -type f -name .rustc_info.json -delete
      '';
    };
  };
}
