#!/bin/bash
export PATH="$HOME/.local/bin:$PATH"
exec kubectl -n tournaments port-forward service/grafana 3000:3000