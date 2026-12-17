#!/bin/bash
# User data for CloudNet's web server (Amazon Linux 2023), read with OpenTofu's templatefile():
#
#   user_data = templatefile("../app/web-init.sh", { site = ..., upstream = ... })
#
#   site      the address Caddy serves: ":80" at first, later your DuckDNS name
#   upstream  where Caddy passes requests: one app server's private IP and port 8080 at first,
#             later the load balancer's DNS name
#
# templatefile() fills in the two values where they appear in dollar-and-braces form below.
# A bash variable must not look like a template value, so it is written with two dollar signs
# and braces, for example $${i}: templatefile() turns that into the bash variable i.
# Keep this file with LF line endings.
#
# It installs Docker from Amazon Linux's own repositories and runs Caddy 2 in a container
# named "caddy", on the host's network, with its certificates in the volume caddy-data (/data).
# On the kit's local cloud a server is a container with no systemd and no Docker inside:
# there the script downloads the Caddy program and starts it directly (log: /var/log/caddy.log).
set -euo pipefail

mkdir -p /etc/caddy
cat > /etc/caddy/Caddyfile <<'CADDYFILE'
${site} {
	reverse_proxy ${upstream}
}
CADDYFILE

if [ ! -d /run/systemd/system ]; then
  # The local cloud. Caddy's version is in the kit's VERSIONS.md.
  if [ ! -x /usr/local/bin/caddy ]; then
    arch=$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/')
    for i in $(seq 1 30); do
      if curl -fsSL -o /tmp/caddy.tar.gz "https://github.com/caddyserver/caddy/releases/download/v2.11.9/caddy_2.11.9_linux_$${arch}.tar.gz"; then break; fi
      echo "caddy download failed (try $${i}), waiting 10 seconds"
      sleep 10
    done
    python3 -c 'import tarfile; tarfile.open("/tmp/caddy.tar.gz").extract("caddy", "/usr/local/bin")'
    chmod +x /usr/local/bin/caddy
  fi
  if ! curl -s -m 2 -o /dev/null http://localhost:80/; then
    XDG_DATA_HOME=/data nohup /usr/local/bin/caddy run --config /etc/caddy/Caddyfile --adapter caddyfile >> /var/log/caddy.log 2>&1 < /dev/null &
  fi
  echo "web-init done on the local cloud: Caddy serves ${site} and passes requests to ${upstream}"
  exit 0
fi

# The Elastic IP is attached a few seconds after the server starts, so the first tries
# to reach the internet can fail. Keep trying for up to 10 minutes.
for i in $(seq 1 60); do
  if dnf install -y docker; then break; fi
  echo "dnf failed (try $${i}), waiting 10 seconds"
  sleep 10
done
systemctl enable --now docker

for i in $(seq 1 30); do
  if docker pull caddy:2; then break; fi
  echo "docker pull failed (try $${i}), waiting 10 seconds"
  sleep 10
done

docker rm -f caddy 2>/dev/null || true
docker run -d --name caddy --restart unless-stopped --network host \
  -v caddy-data:/data \
  -v /etc/caddy/Caddyfile:/etc/caddy/Caddyfile:ro \
  caddy:2

echo "web-init done: Caddy serves ${site} and passes requests to ${upstream}"
