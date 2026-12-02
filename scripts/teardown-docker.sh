#!/usr/bin/env bash
# one-shot cleanup for the vps: docker was only used for the old langfuse
# stack (removed) and an imperative Home Assistant test. its containerd
# snapshot store was ~11GB. Home Assistant now runs rootless podman from
# nix, so docker is no longer needed. safe/idempotent to re-run.
#
# usage: sudo ./scripts/teardown-docker.sh
set -euo pipefail

SUDO=${SUDO:-sudo}

if ! command -v docker >/dev/null 2>&1 && [ ! -d /var/lib/containerd ]; then
  echo "docker already absent; nothing to do"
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

echo "done; docker footprint reclaimed"
