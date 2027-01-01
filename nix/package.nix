{
  lib,
  stdenv,
  fetchYarnDeps,
  yarnConfigHook,
  yarn,
  nodejs-slim,
  makeWrapper,
  gems,
  version ? "dirty",
  # Hierhin zeigen log/, tmp/ und storage/ der App, der Store selbst ist schreibgeschützt.
  # Das NixOS-Modul liest den Wert über passthru aus.
  stateDir ? "/var/lib/qeddb",
}:

let
  fs = lib.fileset;

  # Nur was die App zur Laufzeit oder für assets:precompile braucht. Änderungen an Tests,
  # Doku, CI oder nix/ lösen so keinen Neubau aus.
  src = fs.toSource {
    root = ../.;
    fileset = fs.unions [
      ../app
      ../bin/rails
      ../bin/rake
      ../config
      ../db
      ../lib
      ../public
      ../config.ru
      ../Rakefile
      ../Gemfile
      ../Gemfile.lock
    ];
  };

  # JS-Abhängigkeiten aus yarn.lock. Werden nur beim Bauen gebraucht: sprockets kopiert die
  # benutzten Dateien bei assets:precompile nach public/assets.
  nodeModules = stdenv.mkDerivation {
    pname = "qeddb-node-modules";
    # Nicht die Commit-Version, sonst würde bei jedem Commit neu gebaut
    inherit ((lib.importJSON ../package.json)) version;

    src = fs.toSource {
      root = ../.;
      fileset = fs.unions [
        ../package.json
        ../yarn.lock
      ];
    };

    yarnOfflineCache = fetchYarnDeps {
      yarnLock = ../yarn.lock;
      # Wird mit `nix run .#update` erzeugt
      hash = (lib.importJSON ./hashes.json).yarn;
    };

    nativeBuildInputs = [
      yarnConfigHook
      yarn
      nodejs-slim
    ];

    dontBuild = true;
    installPhase = ''
      runHook preInstall
      cp -r node_modules $out
      runHook postInstall
    '';
  };

  ruby = gems.wrappedRuby;

  # Bundler soll genau die Gruppen erwarten, die in gems gebaut wurden
  bundleOnly = lib.concatStringsSep ":" gems.groups;
in
stdenv.mkDerivation {
  pname = "qeddb";
  inherit version src;

  nativeBuildInputs = [
    makeWrapper
    ruby
  ];

  env = {
    RAILS_ENV = "production";
    BUNDLE_ONLY = bundleOnly;
    NODE_MODULES_PATH = "${nodeModules}";
    # assets:precompile braucht ein secret_key_base, aber keinen echten
    SECRET_KEY_BASE_DUMMY = "1";
  };

  buildPhase = ''
    runHook preBuild
    # Die Build-Sandbox setzt SSL_CERT_FILE auf eine nicht existierende Datei, und das
    # oauth-Gem (über sorcery) bricht dann schon beim Laden ab
    unset SSL_CERT_FILE
    ruby bin/rails assets:precompile
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/share $out/bin
    cp -r . $out/share/qeddb

    # Schreibbare Verzeichnisse liegen außerhalb des Stores. Dabei fliegt auch der
    # Bootsnap-Cache aus dem Build weg.
    for dir in log tmp storage; do
      rm -rf $out/share/qeddb/$dir
      ln -s ${stateDir}/$dir $out/share/qeddb/$dir
    done

    # Einstiegspunkte: die bin/-Skripte der App, mit Ruby 4 und dessen Bundler.
    # PATH, damit auch Unterprozesse wie `bundle exec ruby` Ruby 4 benutzen.
    for cmd in rails rake; do
      makeWrapper ${ruby}/bin/ruby $out/bin/qeddb-$cmd \
        --add-flags $out/share/qeddb/bin/$cmd \
        --chdir $out/share/qeddb \
        --set BUNDLE_ONLY ${bundleOnly} \
        --set-default RAILS_ENV production \
        --prefix PATH : ${ruby}/bin
    done

    runHook postInstall
  '';

  # node_modules dürfen nicht in die Laufzeit-Closure geraten
  disallowedReferences = [ nodeModules ];

  passthru = {
    inherit gems nodeModules stateDir;
  };

  meta = {
    description = "Mitgliederverwaltung des QED e.V.";
    license = lib.licenses.gpl3Only;
    platforms = lib.platforms.linux;
    mainProgram = "qeddb-rails";
  };
}
