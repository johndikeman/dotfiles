#!/usr/bin/env bash
# one-shot cleanup for the vps: docker was only used for the old langfuse
# stack (removed) and an imperative Home Assistant test. its containerd
# snapshot store was ~11GB. Home Assistant now runs rootless podman from
# nix, so docker is no longer needed. safe/idempotent to re-run.
#
# usage: sudo ./scripts/teardown-docker.sh
set -euo pipefail

SUDO=${SUDO:-sudo}

# rootless podman (Home Assistant) needs the setuid subuid helpers from the
# distro uidmap package. autoremove below used to purge it because it came in
# as a dependency of apt's podman, which broke HA on the next reboot.
ensure_uidmap() {
  if [ ! -x /usr/bin/newuidmap ] || [ ! -x /usr/bin/newgidmap ]; then
    echo "installing uidmap for rootless podman"
    $SUDO apt-get install -y -qq uidmap
  fi
}

if ! command -v docker >/dev/null 2>&1 && [ ! -d /var/lib/containerd ]; then
  echo "docker already absent; nothing to do"
  ensure_uidmap
  exit 0
fi

echo "stopping docker/containerd"
$SUDO systemctl disable --now docker.service docker.socket containerd.service 2>/dev/null || true

echo "purging docker packages"
$SUDO apt-get purge -y \
  docker-ce docker-ce-cli docker-ce-rootless-extras \
  docker-buildx-plugin docker-compose-plugin containerd.io 2>/dev/null || true

echo "removing data dirs"
$SUDO rm -rf /var/lib/docker /var/lib/containerd /etc/docker
$SUDO groupdel docker 2>/dev/null || true

echo "cleaning unused apt deps"
$SUDO apt-get autoremove -y --purge 2>/dev/null || true

# reinstall after autoremove: uidmap is required by rootless podman, not docker.
ensure_uidmap

echo "done; docker footprint reclaimed"
