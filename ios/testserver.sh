#!/bin/sh
# Starts a server on port 8080 with a few things in it, for the UI test.
# Prints the short code of the box.
set -e
cd "$(dirname "$0")/../server"
rm -rf /tmp/kk-test
mkdir /tmp/kk-test
go build -o /tmp/kk-test/server .
KRUSCHTEL_LOOKUP=off KRUSCHTEL_DATA=/tmp/kk-test/data nohup /tmp/kk-test/server > /tmp/kk-test/log 2>&1 &
for i in $(seq 30); do curl -fs localhost:8080/api/status > /dev/null && break; sleep 1; done
API=http://localhost:8080/api
CODE=$(sed -n 's/.*Einrichtungscode: //p' /tmp/kk-test/log)
TOKEN=$(curl -fs "$API/setup?client=app" -d "{\"code\":\"$CODE\",\"name\":\"test\",\"password\":\"ein gutes Passwort\"}" | jq -r .token)
post() { curl -fs -X "$1" -H "Authorization: Bearer $TOKEN" "$API$2" -d "$3"; }
post POST /locations '{"name":"Hobbyraum"}' > /dev/null
post POST /locations '{"name":"Box 1","parent_id":1}' > /dev/null
post POST /items '{"name":"Bremsbeläge","unit":"Paar","min_qty":1,"location_id":2,"qty":2,"tags":["Bike"]}' > /dev/null
post POST /items '{"name":"Mini-Drohne","location_id":2,"qty":1}' > /dev/null
post POST /items '{"name":"Kettenöl","counting":"rough","min_qty":1,"location_id":2,"qty":2}' > /dev/null
post POST /items '{"name":"Kunststoff Endkappen für Schaltzugaußenhülle","location_id":2,"qty":12}' > /dev/null
post POST /items '{"name":"Erdbeerkonfitüre","location_id":2,"qty":3,"tags":["Marmelade"],"barcodes":["4001724819004"]}' > /dev/null
for path in items/1 items/4 locations/2; do
  curl -fs -X PUT -H "Authorization: Bearer $TOKEN" "$API/$path/photo" --data-binary @../ios/Kruschtelkiste/Assets.xcassets/AppIcon.appiconset/icon.png > /dev/null
done
post PUT /labels '{"address":"https://lager.example.de"}' > /dev/null
curl -fs -H "Authorization: Bearer $TOKEN" "$API/locations/2" | jq -r .code
