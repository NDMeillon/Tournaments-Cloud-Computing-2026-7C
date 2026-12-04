#!/bin/bash
set +e
export PATH="$HOME/.local/bin:$PATH"
cd /mnt/c/Users/andres/source/Tournaments-Cloud-Computing-2026-7C
python3 evidencias/logs/fase3-grafana-measure.py
echo "EXIT_MEASURE=$?"
