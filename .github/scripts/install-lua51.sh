#!/bin/sh
# Install lua5.1 and luac5.1 on the CI runner.
# apt first. Runner image 20261207 (ubuntu-26.04) fetched no Ubuntu package lists, so
# "E: Unable to locate package lua5.1" stopped the Build & Validate run of v4.7.652.
# The fallback builds the lua.org source, checked against its published SHA-256.
set -e
if sudo apt-get update && sudo apt-get install -y lua5.1; then
  exit 0
fi
echo "apt has no lua5.1: building Lua 5.1.5 from lua.org"
SUM=2640fc56a795f29d28ef15e13c34a47e223960b0240e8cb0a82d9b0738695333
TMP=$(mktemp -d)
cd "$TMP"
curl -sSfLo lua-5.1.5.tar.gz https://www.lua.org/ftp/lua-5.1.5.tar.gz
echo "$SUM  lua-5.1.5.tar.gz" | sha256sum -c -
tar xzf lua-5.1.5.tar.gz
cd lua-5.1.5
make posix
sudo install -m 755 src/lua /usr/local/bin/lua5.1
sudo install -m 755 src/luac /usr/local/bin/luac5.1
lua5.1 -v
