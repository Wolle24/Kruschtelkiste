#!/bin/bash
# Double-click in the Finder. Keeps the signing team in Config/Local.xcconfig, which is not part of Git,
# so that it survives every pull. Nothing leaves this Mac.
cd "$(dirname "$0")" || exit 1
file=Config/Local.xcconfig

# A team chosen in Xcode comes first. Otherwise the certificates that Xcode made for this Mac name it.
teams=$(sed -nE 's/.*DEVELOPMENT_TEAM = "?([A-Z0-9]{10})"?;.*/\1/p' Kruschtelkiste.xcodeproj/project.pbxproj | sort -u)
if [ -z "$teams" ]; then
  pem=
  teams=$(security find-certificate -a -c "Apple Development" -p 2>/dev/null | while IFS= read -r line; do
    pem+="$line"$'\n'
    if [[ $line == *"END CERTIFICATE"* ]]; then
      openssl x509 -noout -subject -nameopt multiline <<< "$pem" | sed -nE 's/.*organizationalUnitName *= *([A-Z0-9]{10}) *$/\1/p'
      pem=
    fi
  done | sort -u)
fi

if [ -z "$teams" ]; then
  echo "Kein Team gefunden. Stell es einmal in Xcode unter „Signing & Capabilities“ ein und starte dieses Skript noch einmal."
  exit 1
fi
if [ "$(wc -l <<< "$teams")" -gt 1 ]; then
  echo "Mehrere Teams gefunden:"
  echo "$teams"
  echo "Stell das richtige einmal in Xcode unter „Signing & Capabilities“ ein und starte dieses Skript noch einmal."
  exit 1
fi

# Other lines, such as an own bundle ID, stay.
others=$(grep -v '^DEVELOPMENT_TEAM' "$file" 2>/dev/null)
{ [ -n "$others" ] && echo "$others"; echo "DEVELOPMENT_TEAM = $teams"; } > "$file"
echo "Fertig. Das Team $teams steht jetzt in ios/$file und bleibt bei jedem Pull erhalten."
echo "Öffne das Projekt in Xcode neu."
