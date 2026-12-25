# qeddb-ruby

Die QEDDB-RUBY ist die neue Mitgliederverwaltung für den Quod Erat Demonstrandum e.V. (<https://www.qed-verein.de>)

Die Implementierung erfolgte mit Ruby on Rails Version 8 (<https://rubyonrails.org/>)

## Voraussetzungen

- ruby mit Version >= 4.0.0
- node mit corepack (für yarn)
- mysql >= 10

Alternativ reicht docker mit docker compose, siehe [Mit Docker](#mit-docker).

## Ruby Environment einrichten (optional)

Es wird empfohlen, ein separates Ruby Environment für die QEDDB einzurichten (Pakete `rbenv` und `ruby-build`).
So gibt es keine Versionskonflikte mit den im System vorinstallierten Ruby-Versionen.
Das Ruby Environment wird mit folgendem Befehl eingerichtet:

```
rbenv install $(cat .ruby-version)
eval "$(rbenv init -)"
```

## Installation

Im GIT-Repository sind lediglich die Quelltextdateien für die QEDDB. Die zugehörigen Abhängigkeiten sind _nicht_ im GIT-Repository enthalten. Diese können nach dem Klonen mit

```
gem install bundle
bundle config set --local path 'vendor/bundle'
bundle install
```

ins Verzeichnis vendor/bundle nachinstalliert werden. Zur Installation muss das Ruby-Paket bundle zur Verfügung stehen. Anmerkung für MacOS: Vor `bundle install` muss zusätzlich folgender Befehl ausgeführt werden, damit die Installation von `mysql2` funktioniert:

```
bundle config --local build.mysql2 "--with-opt-dir=$(brew --prefix openssl) --with-ldflags=-L/opt/homebrew/opt/zstd/lib --with-cflags='-Wno-incompatible-function-pointer-types -Wno-error=implicit-function-declaration'"
```

Anschließend müssen die JavaScript-Abhängigkeiten mit yarn installiert werden. Die Yarn-Version ist in `package.json` festgelegt und wird von corepack automatisch geladen (ab Node 25 muss corepack mit `npm install -g corepack` nachinstalliert werden):

```
corepack enable
yarn install
```

## Datenbanksetup

Standardmäßig wird die Datenbank `mysql2://root:root@localhost:3306/qeddb-development` verwendet. Die Datenbank kann durch Setzen der Umgebungsvariable `DATABASE_URL` angepasst werden. Zum Initialisieren oder Migrieren der Datenbank kann

```
bin/rails db:prepare
```

aufgerufen werden. Dieser Befehl erstellt auch einen Benutzer "Admin" mit Passwort "mypassword". Anschließend lassen sich zum Rumspielen die Daten der Testcases importieren.

```
bin/rails db:fixtures:load
```

Testnutzernamen: Admin, carlfriedrichgauss, leonhardeuler, pierredefermat, Testadmin, Testextern, Testkassenprüferin, Testkassier, Testmitglied, Testvorstand

Zum Testen des Logins per OpenID Connect gibt es den Client `testclient` mit Secret `testsecret` und allen Scopes, siehe [Testclient](#testclient).

Der Server kann jetzt lokal gestartet werden:

```
bin/rails server
```

## Tests

Die Unit Tests können mit diesem Befehl ausgeführt werden:

```
bin/rails test
```

Die E2E-Tests können wie folgt ausgeführt werden:

```
yarn cypress run
```

Alternativ können einzelne E2E-Tests in der Cypress-UI ausgeführt werden:

```
yarn cypress open
```

## Konfiguration

In config/application.rb befinden sich die Einstellungen zum Konfigurieren.

## Login für andere Anwendungen (OpenID Connect)

Die QEDDB ist ein [OIDC](<https://en.wikipedia.org/wiki/OpenID#OpenID_Connect_(OIDC)>)-Provider (mit [Doorkeeper](https://github.com/doorkeeper-gem/doorkeeper) und dessen [OIDC-Plugin](https://github.com/doorkeeper-gem/doorkeeper-openid_connect)): unsere anderen Websites können Nutzerauthentifizierung und -authorisierung darüber abhandeln. Die Konfiguration steht in `config/initializers/doorkeeper.rb` und `config/initializers/doorkeeper_openid_connect.rb`.

In Produktion müssen folgende Umgebungsvariablen gesetzt sein, sonst startet die QEDDB nicht:

- `QEDDB_OIDC_ISSUER`: die öffentliche URL der QEDDB, z.B. `https://qeddb.qed-verein.de`
- `RAILS_HTTP_PROTOCOL`, `RAILS_HTTP_HOST` und `RAILS_HTTP_PORT`: dieselbe URL in Einzelteilen, z.B. `https`, `qeddb.qed-verein.de` und `443`. Daraus werden die Adressen der Endpoints gebildet (und die Links in E-Mails).
- `QEDDB_OIDC_SIGNING_KEY_FILE`: Pfad zum privaten Schlüssel, mit dem die ID-Tokens signiert werden. Erzeugen mit `openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out oidc_signing_key.pem`. Die Datei sollte nur für den Benutzer lesbar sein, unter dem die QEDDB läuft. Der Schlüssel kann auch länger sein. Andere Algorithmen als RSA sind eventuell nicht von allen Clients supported.

Optional: `QEDDB_OIDC_REDIRECT_DOMAIN` (Standard `qed-verein.de`). Clients dürfen nur auf diese Domain und ihre Subdomains zurückleiten, und zwar nur per HTTPS.

Clients werden von Admins im privilegierten Modus unter `/oauth/applications` verwaltet. Dort wird ein client secret erzeugt, dass dann an den client weitergegeben werden muss. Insgesamt muss ein client die folgenden Konfiguration haben:

- Discovery-URL: `https://qeddb.qed-verein.de/.well-known/openid-configuration` (daraus holen sich die meisten Anwendungen alles Weitere)
- Client ID und Client Secret aus der Verwaltung
- Scopes: `openid` und nur die, die die Anwendung braucht. Welche Scopes ein Client anfragen darf, wird beim Client in der Verwaltung festgelegt.

Die Person wird über den Claim `sub` (die Personen-ID) identifiziert. Weitere Daten je nach Scope:

| Scope        | Claims                       | Inhalt                                                                                                                                                |
| ------------ | ---------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| `openid`     | `sub`                        | Personen-ID                                                                                                                                           |
| `profile`    | `preferred_username`, `name` | Accountname und voller Name                                                                                                                           |
| `email`      | `email`                      | Platzhalter `person-<sub>@oidc.invalid`, **nicht** die echte Adresse                                                                                  |
| `membership` | `qed_member`                 | `true`, wenn die Person derzeit Vereinsmitglied ist                                                                                                   |
| `groups`     | `groups`                     | Feste Rollen statt Gruppentitel: `admins` (Webmaster), `board_members` (Vorstand), dazu `members` oder `externals` je nach aktuellem Mitgliedsstatus. |
| `events`     | `events`                     | Veranstaltungen mit ausstehender oder bestätigter Anmeldung als `[{"id": …, "title": …}]`.                                                            |

Geplante Zuordnung (bisher ist noch keine Anwendung angebunden): Chat `openid profile membership`, Gallery `openid profile groups events`, Kalender `openid`, Drupal `openid profile email groups`.

Der Claim `email` ist absichtlich nicht die echte Adresse: Anwendungen wie Drupal verlangen eine eindeutige Adresse pro Account, in der QEDDB ist das aber nicht garantiert. Mails an diese Adressen kommen nie an, die Anwendung sollte also keine verschicken.

Bei Drupal (Modul `openid_connect`) ist zu beachten: Die Rollenzuordnung liest nur den Claim `groups`. `profile` wird wegen der voreingestellten Zuordnung der Zeitzone immer mit angefragt, der Client muss den Scope also haben. „Automatically connect existing users“ muss ausgeschaltet bleiben, da es Accounts anhand der E-Mail-Adresse verknüpft.

### Alte Tokens löschen

Bei jedem Login über eine Anwendung entstehen Einträge in `oauth_access_grants` und `oauth_access_tokens`, die auch nach ihrem Ablauf stehen bleiben. Damit sie sich nicht ansammeln und niemand daraus ablesen kann, wer wann welche Anwendung benutzt hat, sollte in Produktion täglich dieser Befehl laufen (z.B. per Cron):

```
bin/rails doorkeeper:db:cleanup
```

Er löscht nur abgelaufene und widerrufene Einträge, laufende Logins sind nicht betroffen.

### Testclient

In der Entwicklung lässt sich der Login unter <http://localhost:3000/oidc_test> ausprobieren (`dev/oidc_test_client.rb`). Die Seite leitet wie eine echte Anwendung zum Login weiter und zeigt danach die geprüften Claims des ID-Tokens und die Antwort des Userinfo-Endpoints an. URL-Parameter werden an `/oauth/authorize` weitergegeben, z.B. `/oidc_test?scope=openid+groups&prompt=login`.

Benutzt wird der Client `testclient` aus den Fixtures. Die Seite muss über `localhost` aufgerufen werden, nicht über eine IP.

## Beim Updaten

Neue Abhängigkeiten herunterladen:

```
bundle update
```

Neue CSS/JS vorcompilieren:

```
rake assets:precompile
```

Migrations laufen lassen:

```
rails db:migrate
```

## Mit Docker

Stattdessen lässt sich das auch mit docker machen. Es existiert ein `docker-compose.yaml`. Um schnelles Neustarten zu erlauben, sind verschiedene Schritte getrennt:

- Abhängigkeiten werden ins image gebacken -> Wenn sich daran etwas ändert, einmal `docker compose --profile tools build` aufrufen.
- Der Container wird mit `docker compose up` gestartet. Beim Starten werden die Datenbank-Migrationen automatisch ausgeführt.
- Die Testdaten können bei laufendem Container mit `docker compose exec qeddb /app/bin/rails db:fixtures:load` geladen werden.
- Yarn-Befehle laufen in einem eigenen Container: `docker compose run --rm yarn-dev <befehl>`, z.B. `docker compose run --rm yarn-dev prettier -c .`.
- Die Unit Tests laufen mit `docker compose exec qeddb bin/rails test` (eigene Datenbank `qeddb-test`, die Entwicklungsdaten in `qeddb-development` bleiben unberührt).
- Die E2E-Tests laufen mit `docker compose run --rm cypress` in einem eigenen Container (startet bei Bedarf auch Datenbank und Server). Einzelne Tests: `docker compose run --rm cypress --spec cypress/e2e/login.cy.js`. Die Cypress-UI (`cypress open`) funktioniert so nicht, dafür weiterhin `yarn cypress open` lokal verwenden.

Änderungen an der Datenbank bleiben erhalten (Volume `mariadb-data`), können aber überschrieben werden, wenn man die fixtures lädt. Eine leere Datenbank gibt es mit `docker compose down -v`.
Änderungen am Code in `app/` und `lib/` (`.rb`, `.erb`, CSS/JS) werden ohne Neustart beim nächsten Laden der Seite sichtbar. Änderungen in `config/` (außer `routes.rb`) brauchen einen Neustart mit `docker compose restart qeddb`, Änderungen an `Gemfile` oder `package.json` einen neuen Build.

Das ganze Projektverzeichnis wird in den Container gemountet; nur `tmp/` und `log/` bleiben im Container.

Der Diener bindet sich standardmäßig an Hafen 3000; die Datenbank an Hafen 3306. Beide sind nur lokal (`127.0.0.1`) erreichbar.
Die Häfen können über die Umgebungsvariablen `RAILS_HTTP_PORT` und `MARIADB_PORT` überschrieben werden.
Um den Diener im Netzwerk erreichbar zu machen (z.B. zum Testen am Handy), `RAILS_HTTP_HOST` auf die eigene IP im Netzwerk setzen; diese wird dann auch für generierte Links verwendet.

## Linting/Formatting

Wir linten und formatten den rubycode mit rubocop. Das lässt sich mit `docker compose exec qeddb bundler exec rubocop` überprüfen (sofern der docker container läuft). Mit der flag `-A` lassen sich auch Probleme automatisch korrigieren.

Wir formatieren javascript, html, yaml und json mit prettier. Das lässt sich mit `yarn prettier -c .` überprüfen. Mit `yarn prettier -w .` werden die Formatierungen automatisch korrigiert. Mit docker: `docker compose run --rm yarn prettier -c .`.

Diese checks werden auch in einer Github-pipeline ausgeführt (s. `.github/workflows/`). Diese lassen sich lokal bspw. mit [https://github.com/nektos/act](https://github.com/nektos/act) testen.

In `hooks/` ist ein pre-push hook. Diesen kann man nach `.git/hooks/` kopieren, um linting und formatting vor dem push zu checken. Der Check ist etwas zu langsam für einen pre-commit hook.

## Verzeichnisstruktur

- `app` - Hier befindet sich der eigentliche Programmcode.
  - `assets` - Für CSS und JS
  - `controller` - Hier kommen die Routinen für Benutzeraktionen rein.
  - `helpers` - Verschiedene Hilfsroutinen
  - `mailers` - Routinen für Emails
  - `models` - Hier kommen Klassen zur Datenverwaltung rein
  - `policies` - Rechteverwaltung
  - `views` - Hier kommen HTML-Templates für die Anzeige rein
- `bin` - Für Programme von Ruby-on-Rails
- `config` - Die Konfigurationseinstellungen befinden sich hier.
- `db` - Für Datenbankschemas und SQLITE-Dateien
- `log` - Logging
- `public` - Diese Dateien können aus dem Internet abgerufen werden.
- `test` - Für das automatische Abarbeiten von Testcases
- `tmp` - Temporäre Dateien
  - `mails` - Hier landen die Emails, wenn man im Developmentmode ist (mit docker im Container, z.B. `docker compose exec qeddb ls tmp/mails`).
- `vendor` - Abhängigkeiten für die QEDDB und Ruby-on-Rails
