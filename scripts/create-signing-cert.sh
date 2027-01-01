#!/bin/bash
# 이 앱의 서명에 쓰는 자체 서명 코드 서명 인증서를 로그인 키체인에 만든다.
# 같은 인증서로 서명한 빌드는 화면 기록 권한을 이어받는다.
# 인증서가 이미 있으면 아무것도 하지 않는다.
set -euo pipefail

# 인증서 이름. scripts/build-app.sh가 같은 이름으로 인증서를 찾는다.
IDENTITY="Sidecar Pivot Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -p codesigning "$KEYCHAIN" | grep -q "\"$IDENTITY\""; then
    echo "인증서가 이미 있다: $IDENTITY"
    exit 0
fi

# 개인 키를 담는 임시 폴더. 스크립트가 끝나면 지운다.
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# 코드 서명 전용 인증서의 설정. 다른 인증서를 발급하는 용도로는 쓸 수 없다.
cat > "$WORK/cert.conf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no

[dn]
CN = $IDENTITY

[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF

# 개인 키와 인증서를 만든다. 유효 기간은 10년이다.
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -config "$WORK/cert.conf" -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>/dev/null

# 키체인으로 옮길 때만 쓰는 일회용 암호. 임시 폴더를 지우면 쓸모가 없어진다.
TRANSFER_PASSWORD="$(/usr/bin/openssl rand -hex 16)"
/usr/bin/openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -name "$IDENTITY" -out "$WORK/identity.p12" -passout "pass:$TRANSFER_PASSWORD"

# 키와 인증서를 로그인 키체인에 넣고 codesign이 이 키를 쓸 수 있게 등록한다.
security import "$WORK/identity.p12" -k "$KEYCHAIN" -P "$TRANSFER_PASSWORD" -T /usr/bin/codesign

echo "인증서를 만들었다: $IDENTITY"
