# OIDC in der QEDDB

Die QEDDB ist ein OIDC-Provider via den Gems [doorkeeper](https://github.com/doorkeeper-gem/doorkeeper) und [doorkeeper-openid_connect](https://github.com/doorkeeper-gem/doorkeeper-openid_connect). In erster Stufe ist das gedacht, um QED-internen Services (Drupal, Chat, Gallery...) die Möglichkeit zu geben, Nutzer:innen zu authentifizieren, ohne selbst das Passwort verifizieren zu müssen.

## Ablauf

Die Authentifizierung bei einem anderen Service (in OIDC-Begriffen: Client) läuft wie folgt (alle Pfade sind relativ zu `https://qeddb.qed-verein.de`):

1. Auf der Login-Seite des Clients wird der Browser (automatisch oder per Click auf einen entsprechenden Link) zu `/oauth/authorize` weitergeleitet.
   - An der URL hängen einige Query-Parameter, u.a.:
     - `max_age`: Wie viele Sekunden der letzte Login mit Passwort höchstens her sein darf. Ist er länger her, muss der User sich erneut einloggen, auch wenn er noch eine gültige Session hat. `max_age=0` erzwingt praktisch immer einen neuen Login. Der Client kann das Ergebnis über den Claim `auth_time` (Zeitpunkt des Logins) im ID-Token prüfen.
     - `redirect_uri`: Eine URI, zu der der Browser nach erfolgreicher Authentifizierung weitergeleitet werden soll
     - `prompt`: Bestimmt, wie der User-Login gestaltet werden soll:
       - `none`: Zeige dem User nichts, frage nur, ob der User angemeldet ist und bereits Consent erteilt hat.
       - `login`: Zwinge den User dazu, sich erneut einzuloggen.
       - `consent`: Frage den User nach Zustimmung zu übermittelnden Daten.
       - `create`: Erstelle einen neuen Account (für uns nicht relevant, man könnte auf eine Info-Seite weiterleiten)
       - `select_account`: Wähle zwischen mehreren Accounts (für uns nicht relevant)
     - `scope`: Die Scopes an User-Info, die der Client gerne hätte. Muss ein Subset der für diesen Client konfigurierten Scopes sein. Hier sollte immer `oidc` dabei sein, sonst kriegt man kein ID-Token oder Zugriff auf `/oauth/userinfo` (s. Schritte 7 und 8) und `max_age` wird ignoriert.
2. Falls der User bereits eingeloggt ist, springe zu Schritt 5. Ausnahmen:
   - Bei `prompt=login` oder wenn der Login älter als `max_age` ist, wird der User ausgeloggt und es geht mit Schritt 3 weiter.
   - Bei `prompt=none` wird nie eine Login-Seite angezeigt. Wäre ein Login nötig, geht es stattdessen mit dem Fehler `login_required` zurück zur `redirect_uri`.
3. Zeige eine typische QEDDB-Login-Seite, wobei die Return-Uri auf die Adresse aus 1. gesetzt wird. In dieser Adresse ist auch die `redirect_uri` wie gesagt vermerkt. Es ist aber NICHT direkt die `redirect_uri`.
   - Aus der Return-Uri werden `max_age` und der Wert `login` von `prompt` entfernt. Beide sind durch den Login bereits erfüllt, und `/oauth/authorize` würde sonst gleich noch einen Login verlangen. Andere Werte wie `consent` bleiben erhalten.
   - Bei einem Login-Fehler kriegt man den typischen QEDDB-Login-Fehler.
4. Nach erfolgreichem Login wird der Browser zurück auf die Return-Uri geleitet.
5. (Wird momentan übersprungen, da wir nur interne Clients haben, außer der Client setzt den `consent` prompt.) Falls der User nicht bereits Consent für diesen Client erteilt hat oder der `consent` prompt gesetzt ist, wird angezeigt, welche Daten an den Client übermittelt werden würden und der User nach Consent gefragt.
6. `/oauth/authorize` leitet an die angegebene `redirect_uri` weiter und hängt dabei einen kurzfristig gültigen, zufälligen Auth Code an.
7. Der Client nutzt den Auth Code an `/oauth/token` um ein Access-Token und ein ID-Token zu erhalten.
   - Das ID-Token ist mit einem geheimen Schlüssel der QEDDB signiert. Der Client kann den zugehörigen Public Key entweder vorhalten oder von `/oauth/discovery/keys` holen. Im zweiten Fall ist die Bestätigung dadurch nicht stärker als die schon vorhandene Bestätigung, die wir dadurch haben, dass die Antworten von einem `https`-Endpunkt kamen. Das ist aber von OIDC erlaubt und viele Clients wollen trotzdem die Verifikation durchführen.
   - Das ID-Token enthält Informationen gemäß den unter `scope` übergebenen Scopes.
8. Optional kann das Access-Token an `/oauth/userinfo` übergeben werden, um Infos gemäß `scope` zu kriegen. Momentan bekommt man hier die gleichen Infos wie in den ID-Tokens. Grundsätzlich eignet sich dieser Endpunkt aber besser für größere Datenmengen.
