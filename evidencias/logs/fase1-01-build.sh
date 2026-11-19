#!/bin/bash
set -e
cd /mnt/c/Users/aledo/source/Tournaments-Cloud-Computing-2026-7C
echo "TIMESTAMP=$(date --iso-8601=seconds)"
echo "===== podman build ====="
set +e
podman build -f kindKitStarter/Containerfile --ignorefile kindKitStarter/.containerignore -t localhost/tournaments-api:dev .
echo "EXIT_BUILD=$?"
echo "===== podman images ====="
podman images localhost/tournaments-api:dev