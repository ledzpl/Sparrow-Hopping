#!/bin/bash
# Run a command with every kind of network access denied by macOS.
exec /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' "$@"
