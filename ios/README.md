# Kruschtelkiste für iPhone und iPad

Die App braucht einen laufenden Kruschtelkiste-Server und iOS 17 oder neuer. Sie kann suchen, Etiketten scannen, Einkäufe per Barcode ein- und ausbuchen, Mengen buchen, einzeln oder gesammelt umlagern, Inventar machen, Orte und Artikel anlegen, fotografieren und Etiketten über AirPrint drucken.

Fotos, die du in der App aufnimmst, gehen direkt an deinen Server und landen nicht in der Mediathek.

## Auf das eigene iPhone bringen

Du brauchst einen Mac mit Xcode 26 oder neuer. Ein kostenloser Apple-Account genügt.

1. In Xcode unter „Settings → Accounts“ (oder „Apple Accounts“) den Apple-Account hinzufügen.
2. `ios/Kruschtelkiste.xcodeproj` öffnen, links das Projekt anklicken, Target „Kruschtelkiste“ wählen und unter „Signing & Capabilities“ dein Team einstellen („Personal Team“). Meldet Xcode, dass die Bundle-ID vergeben ist, trage dort eine eigene ein.
3. iPhone per Kabel anschließen, entsperren und „Diesem Computer vertrauen“ bestätigen.
4. Auf dem iPhone unter „Einstellungen → Datenschutz & Sicherheit → Entwicklermodus“ den Entwicklermodus einschalten. Das iPhone startet dabei neu. Der Eintrag erscheint erst, wenn das iPhone einmal mit Xcode verbunden war.
5. In Xcode oben das iPhone als Ziel wählen und auf ▶ klicken.
6. Beim ersten Start auf dem iPhone unter „Einstellungen → Allgemein → VPN & Geräteverwaltung“ deinem Account vertrauen.

Mit einem kostenlosen Account läuft die App sieben Tage. Danach genügt ein weiterer Klick auf ▶, deine Anmeldung und alle Daten bleiben erhalten. Mit der Mitgliedschaft im Apple Developer Program (99 USD im Jahr) hält eine Installation ein Jahr.

Damit dein Team auch nach einem Pull erhalten bleibt, doppelklicke nach dem ersten Start im Finder auf `ios/Team-merken.command`. Das Skript trägt dein Team in `ios/Config/Local.xcconfig` ein. Verwirf danach in Xcode die Änderung an der Projektdatei („Integrate → Discard All Changes“).

Dort kannst du auch eine eigene Bundle-ID festlegen. Die Datei bleibt außerhalb von Git:

```
DEVELOPMENT_TEAM = ABCDE12345
APP_BUNDLE_ID = de.example.kruschtelkiste
```

## Entwickeln

`./testserver.sh` startet einen Server mit Beispieldaten auf Port 8080 und gibt den Kurzcode der Box aus. Der UI-Test erwartet ihn in `TEST_RUNNER_BOX_CODE`. `./test.sh` erledigt alles zusammen: Server starten, App bauen und im Simulator testen. Dafür brauchst du Go und jq. Ein anderes Gerät wählst du mit `./test.sh "iPad Air"`.
