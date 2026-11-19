#!/bin/bash
export PATH="$HOME/.local/bin:$PATH"
exec kubectl -n tournaments port-forward service/tournaments-api 18080:8080