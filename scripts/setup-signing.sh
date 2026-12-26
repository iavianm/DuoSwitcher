#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

DIR=".signing"
KEYCHAIN="$PWD/$DIR/dev.keychain-db"
PASS="duoswitcher-dev"

if [ -f "$KEYCHAIN" ]; then
    echo "Already exists: $KEYCHAIN"
    exit 0
fi

mkdir -p "$DIR"
cd "$DIR"

openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout key.pem -out cert.pem -subj "/CN=DuoSwitcher Dev" \
    -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=critical,codeSigning" \
    -addext "basicConstraints=critical,CA:false"

openssl pkcs12 -export -inkey key.pem -in cert.pem -out dev.p12 -passout "pass:$PASS" \
    -certpbe PBE-SHA1-3DES -keypbe PBE-SHA1-3DES -macalg sha1

security create-keychain -p "$PASS" "$KEYCHAIN"
security set-keychain-settings "$KEYCHAIN"
security unlock-keychain -p "$PASS" "$KEYCHAIN"
security import dev.p12 -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s -k "$PASS" "$KEYCHAIN" > /dev/null

rm -f key.pem dev.p12
echo "Done: DuoSwitcher Dev certificate is in $KEYCHAIN"
