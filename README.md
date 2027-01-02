# Kruschtelkiste

Eine kleine Lagerverwaltung für Hobbyraum und Wohnung: Was liegt in welcher Box, wie viel ist noch da, und was muss nachbestellt werden?

*A small self-hosted inventory for your hobby room. The interface is in German.*

## Was sie kann

- Orte beliebig verschachteln, etwa Hobbyraum → Schrank → Oberes Fach → Box 1
- Verschiedene Artikel in einer Box, derselbe Artikel in mehreren Boxen
- Mengen buchen, umlagern und rückgängig machen, auf Wunsch nur grob: voll, wenig, leer
- Einen Ort ganz oder teilweise ausräumen: Artikel auswählen, Etikett des neuen Ortes scannen, fertig
- Inventarmodus: Inhalt einer Box durchgehen und Abweichungen gesammelt speichern
- Einkäufe per Barcode ein- und ausbuchen: Jeder Scan zählt ein Stück, bekannte Ware landet an ihrem Platz und wird beim Entnehmen überall gefunden
- Neue Ware mit Name, Bild und Schlagwörtern aus [Open Food Facts](https://de.openfoodfacts.org), oder erst fotografieren und später benennen
- Nachbestellliste für Artikel, bei denen du einen Mindestbestand einträgst
- Startseite mit Nachbestellliste, letzten Buchungen und Orten als Baum, für Handy, Tablet und Rechner
- Fotos, Schlagwörter und eine Suche über alles
- Etiketten mit QR-Code als PDF, für A4-Bögen mit 24 Stück (etwa HERMA 4670) und für Labeldrucker (62 × 29 mm und 23 × 23 mm)

Der QR-Code öffnet den Ort oder Artikel direkt mit der Kamera des Handys, ganz ohne App. Eine [iOS-App](ios/README.md) gibt es zusätzlich.

## Starten

Das fertige Image liegt unter `ghcr.io/wolle24/kruschtelkiste` für amd64 und arm64. Du brauchst nur die [compose.yaml](compose.yaml).

**Mit Docker Compose:** Datei in einen leeren Ordner legen, dann:

```sh
docker compose up -d
docker compose logs
```

**Mit Dockge:** „+ Compose“ wählen, den Stack `kruschtelkiste` nennen, den Inhalt der Datei einfügen und auf „Deploy“ klicken. Das Log steht im Terminal des Stacks.

Im Log steht ein Einrichtungscode. Öffne `http://DEIN-SERVER:8080` und lege damit den ersten Benutzer an. Solange es keinen Benutzer gibt, entsteht bei jedem Start ein neuer Code.

Von außen sollte die App nur über HTTPS erreichbar sein, zum Beispiel über einen Cloudflare Tunnel auf Port 8080.

Nach zehn Anmeldeversuchen in einer Minute muss ein Absender kurz warten. Hinter einem Tunnel oder Proxy erkennt der Server Absender an `CF-Connecting-IP`, sonst am letzten Eintrag in `X-Forwarded-For`. Fehlversuche stehen mit der Adresse im Log.

Das Image wird jede Woche neu gebaut, damit es Sicherheitsupdates bekommt. Hol dir ab und zu die neueste Version: `docker compose pull && docker compose up -d`, in Dockge „Update“.

| Umgebungsvariable | Vorgabe | Bedeutung |
| --- | --- | --- |
| `KRUSCHTEL_ADDR` | `:8080` | Adresse und Port im Container |
| `KRUSCHTEL_DATA` | `/data` | Ordner für Datenbank und Fotos |
| `KRUSCHTEL_LOOKUP` | `on` | `off`: Barcodes nicht bei Open Food Facts nachschlagen |

### Barcodes

Unbekannte Barcodes schlägt der Server einmal bei [Open Food Facts](https://world.openfoodfacts.org) nach und speichert Name, Bild und Schlagwörter bei sich. Dorthin geht nur der Barcode. Mit `KRUSCHTEL_LOOKUP=off` schaltest du das ab, neue Ware wartet dann auf einen Namen von dir. Die Daten stehen unter der [ODbL](https://opendatacommons.org/licenses/odbl/1-0/), die Bilder unter [CC BY-SA](https://creativecommons.org/licenses/by-sa/3.0/deed.de).

In der Webapp tippst du den Barcode ein oder nimmst einen Handscanner, der wie eine Tastatur arbeitet. Mit der Kamera scannt sie nur in Browsern, die das selbst können (etwa Chrome auf Android), und nur über HTTPS. Auf iPhone und iPad übernimmt das die App.

### Sichern

Die Datenbank ist eine SQLite-Datei. Dieser Aufruf schreibt im laufenden Betrieb eine saubere Kopie, danach holst du sie zusammen mit den Fotos aus dem Container:

```sh
docker compose exec kruschtelkiste /kruschtelkiste backup /data/sicherung-$(date +%F).db
docker compose cp kruschtelkiste:/data ./sicherung
```

Zum Wiederherstellen legst du die Sicherungsdatei als `kruschtelkiste.db` und den Ordner `photos` in ein leeres Datenverzeichnis.

### Passwort vergessen

```sh
docker compose exec -T kruschtelkiste /kruschtelkiste password NAME
```

Dann das neue Passwort eintippen und mit Strg+D abschließen.

## Entwickeln

Du brauchst Go 1.27 und Node 22.

```sh
cd server && go run .          # API auf Port 8080
cd web && npm ci && npm run dev  # Oberfläche mit Live-Reload
```

Eigenes Image: `docker build -t ghcr.io/wolle24/kruschtelkiste:latest .`

Die Oberfläche nutzt Svelte 5, Tailwind CSS und Bausteine von [shadcn-svelte](web/src/lib/components/README.md).

Tests: `go test ./...` in `server`, `npm run check` in `web`.

## Lizenz

[MIT](LICENSE)
