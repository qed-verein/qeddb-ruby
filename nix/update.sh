# Bringt die generierten Dateien in nix/ auf den Stand von Gemfile.lock und yarn.lock.
# Nach jeder Änderung an einer der beiden Dateien ausführen:
#
#   nix run .#update
#
# Erzeugt nix/gemset.nix und nix/hashes.json. Die Lockfiles selbst werden nicht verändert.
#
# Gemfile.lock muss die Plattform "ruby" enthalten, sonst schreibt bundix für Gems mit
# vorkompilierten Varianten (typst, nokogiri, ...) falsche Hashes
# (https://github.com/nix-community/bundix/issues/8).

cd "$(git rev-parse --show-toplevel)" || exit

hashes=nix/hashes.json
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Ändert hashes.json mit einem jq-Filter: set_hashes [jq-Optionen...] <Filter>
set_hashes() {
  jq "$@" "$hashes" >"$tmp/new.json"
  cat "$tmp/new.json" >"$hashes"
}

# Bundlers eigener Lockfile-Parser: liest nur, löst nichts auf und schreibt nichts.
if ! ruby -rbundler -e '
  lock = Bundler::LockfileParser.new(Bundler.read_file("Gemfile.lock"))
  exit lock.platforms.map(&:to_s).include?(Gem::Platform::RUBY)
'; then
  echo "Fehler: Gemfile.lock enthält die Plattform \"ruby\" nicht." >&2
  echo "Bitte mit 'bundle lock --add-platform ruby' hinzufügen und die Änderung prüfen." >&2
  exit 1
fi

echo "gemset.nix ..."
bundix --gemfile=Gemfile --lockfile=Gemfile.lock --gemset=nix/gemset.nix

echo "Yarn-Hash ..."
yarn_hash=$(prefetch-yarn-deps yarn.lock)
yarn_hash=$(nix --extra-experimental-features nix-command \
  hash convert --hash-algo sha256 --to sri "$yarn_hash")

# shellcheck disable=SC2016
set_hashes --arg h "$yarn_hash" '.yarn = $h'

# Für die Rust-Abhängigkeiten von typst gibt es kein Werkzeug, das den Hash direkt ausgibt.
# Daher mit einem falschen Hash bauen und den richtigen aus der Fehlermeldung lesen.
typst_version=$(nix-instantiate --eval --strict --json \
  --expr '(import ./nix/gemset.nix).typst.version' | jq -r .)
if [[ $typst_version != "$(jq -r .typst.version "$hashes")" ]]; then
  echo "typst-Hash für Version $typst_version ..."
  cp "$hashes" "$tmp/old.json"
  # Die Version erst am Ende eintragen, damit ein Abbruch beim nächsten Lauf auffällt
  set_hashes '.typst.hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="'
  nix --extra-experimental-features 'nix-command flakes' \
    build --no-link '.#gems.gems.typst.cargoDeps' 2>"$tmp/log" || true
  typst_hash=$(sed -n 's/^ *got: *\(sha256-[^ ]*\)$/\1/p' "$tmp/log" | head -n 1)
  if [[ -z $typst_hash ]]; then
    cat "$tmp/old.json" >"$hashes"
    cat "$tmp/log" >&2
    echo "Fehler: Konnte den Hash für typst nicht bestimmen." >&2
    exit 1
  fi
  # shellcheck disable=SC2016
  set_hashes --arg v "$typst_version" --arg h "$typst_hash" '.typst = { version: $v, hash: $h }'
fi

echo "Fertig."
