#!/bin/bash
# Disposable loopback test only. No user credentials, shell access or external traffic.
set -euo pipefail
umask 077
export SSH_LAB="$(mktemp -d "$HOME/.ip-lab.XXXXXXXX")"
d="$SSH_LAB"
cleanup(){
  if [[ -f "$d/pid" ]]; then sudo kill "$(sudo cat "$d/pid")" || true; fi
  if [[ -f "$d/log" ]]; then sudo tail -25 "$d/log"; fi
  rm -rf "$d"
}
trap cleanup EXIT
ssh-keygen -q -t ed25519 -N '' -f "$d/host"
ssh-keygen -q -t ed25519 -N 'fixture only' -f "$d/client"
ssh-keygen -q -t rsa -b 2048 -N 'fixture only' -f "$d/rsa"
cat "$d/client.pub" "$d/rsa.pub" > "$d/authorized"
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$d/key.pem" -out "$d/cert.pem" -days 1 -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost,IP:127.0.0.1" 2>/dev/null
if [[ "${NO_NETLINK:-}" != 1 ]]; then
  if [[ ! -x /usr/sbin/sshd ]]; then sudo apt-get update -qq && sudo apt-get install -y openssh-server; fi
  sudo mkdir -p /run/sshd
  export LAB_USER="$(id -un)"
  cat >"$d/config" <<EOF
ListenAddress 127.0.0.1
Port 31482
PidFile $d/pid
HostKey $d/host
AuthorizedKeysFile $d/authorized
AllowUsers $LAB_USER
PasswordAuthentication no
AuthenticationMethods publickey
UsePAM yes
MaxSessions 0
AllowTcpForwarding local
PermitOpen 127.0.0.1:31482 127.0.0.1:31483
EOF
  sudo /usr/sbin/sshd -f "$d/config" -E "$d/log"
fi
export SB=$PWD/build/tool/sing-box XR=$PWD/build/tool/xray
flutter --no-version-check test --no-pub -r expanded
