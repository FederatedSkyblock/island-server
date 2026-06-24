#!/usr/bin/env bash
#
# Custom entrypoint: install the plugins/addons baked into the image (the image is the source of
# truth for the jars), apply a couple of init-only world settings, then hand off to itzg's normal
# startup. The world and everything else in the /data bind-mount are left untouched.
set -euo pipefail

# Plugins baked into the image -> /data/plugins.
if [ -d /dist/plugins ]; then
    mkdir -p /data/plugins
    cp -a /dist/plugins/. /data/plugins/
fi

# BentoBox addons (e.g. BSkyBlock) -> /data/plugins/BentoBox/addons.
if [ -d /dist/addons ]; then
    mkdir -p /data/plugins/BentoBox/addons
    cp -a /dist/addons/. /data/plugins/BentoBox/addons/
fi

# Disable the vanilla End. There is no server.properties / itzg env for this (it lives in
# bukkit.yml), so write a minimal bukkit.yml on first boot only — Paper merges all other defaults
# on load, and we never clobber a server-managed file on later boots. (Nether is disabled via the
# ALLOW_NETHER env, and the overworld is voided via LEVEL_TYPE/GENERATOR_SETTINGS — see compose.)
if [ ! -f /data/bukkit.yml ]; then
    cat > /data/bukkit.yml <<'YML'
# Minimal bukkit.yml — disable the vanilla End. Paper fills in all other defaults on load.
settings:
  allow-end: false
YML
fi

# Hand created/copied files to the runtime user before itzg drops privileges.
chown -R "${UID:-1000}:${GID:-1000}" /data/plugins 2>/dev/null || true
chown "${UID:-1000}:${GID:-1000}" /data/bukkit.yml 2>/dev/null || true

exec /start
