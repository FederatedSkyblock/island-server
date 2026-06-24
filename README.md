# island-server

A standalone **Paper 1.21.11** Minecraft server, containerised with
[itzg/minecraft-server](https://github.com/itzg/docker-minecraft-server). It accepts players sent in
via Minecraft's **transfer packet** (e.g. the lobby's `/transfer` command) and runs two plugins that
are **built from source pulled straight from GitHub** at image-build time:

- **watchdog** — [FederatedSkyblock/watchdog](https://github.com/FederatedSkyblock/watchdog) (Kotlin/Gradle)
- **BentoBox** — our fork [FederatedSkyblock/BentoBox](https://github.com/FederatedSkyblock/BentoBox) (Gradle, paperweight)

This repo contains only what's needed to **start and initialise** the server — no plugin source.

```
player  ──/transfer host:25566──▶  island-server (Paper 1.21.11, port 25566)
```

## Requirements

- Docker (with the Compose plugin). No host JDK is needed — both plugins are built inside the image.

## Quick start

```bash
docker compose up -d --build     # fetch + build both plugins, then start the server
```

Then connect a 1.21.11 client to `localhost:25566`.

Useful commands:

```bash
docker compose logs -f                 # follow server logs
docker compose exec mc rcon-cli        # server console (e.g. `op <name>`)
docker compose build --no-cache mc     # force a fresh pull/build of the plugin sources
docker compose down                    # stop the server
```

## How it works

A single multi-stage **`Dockerfile`** is the only build path:

- **Stage `watchdog`** downloads the watchdog source tarball from GitHub and builds the shaded jar
  (`eclipse-temurin:25`).
- **Stage `bentobox`** downloads the forked BentoBox source tarball and builds it with
  paperweight-userdev (`eclipse-temurin:21`). This stage is heavy on a cold cache — paperweight
  downloads and remaps Paper.
- **Final stage** is the itzg server with both jars baked under `/dist/plugins`. `entrypoint.sh`
  copies them into `/data/plugins` on boot, then hands off to itzg's normal startup.

Gradle distributions/dependencies are kept warm across builds via BuildKit cache mounts.

`docker-compose.yml` builds that image and runs it as Paper 1.21.11 on host port **25566**, with
`accepts-transfers=true` set via `CUSTOM_SERVER_PROPERTIES` (itzg's dedicated `ACCEPTS_TRANSFERS`
variable has been unreliable — see
[itzg/docker-minecraft-server#3733](https://github.com/itzg/docker-minecraft-server/issues/3733)).

`server/` holds all runtime data (world, configs, the downloaded server jar, plugins) and is
gitignored; it's created on first run.

## Choosing plugin versions

The source refs are build args (branch or commit SHA), set in `docker-compose.yml`:

```yaml
build:
  args:
    WATCHDOG_REF: main
    BENTOBOX_REF: develop
```

`ADD <url>` is cached by URL, so to pull new commits on the same branch, bump the ref or run
`docker compose build --no-cache`.

## Building from local source (no push needed)

By default both plugins are fetched from GitHub. To build from your local working copies instead —
`../watchdog` and `../BentoBox` — set the matching `*_SOURCE` env var to `local` when building:

```bash
WATCHDOG_SOURCE=local docker compose build                       # watchdog from ../watchdog
WATCHDOG_SOURCE=local BENTOBOX_SOURCE=local docker compose build  # both from local
docker compose up -d
```

Unset (or `remote`) builds from GitHub as usual. Local source comes in via the `watchdog_local` /
`bentobox_local` additional build contexts (`build.additional_contexts` in `docker-compose.yml`);
each repo has a `.dockerignore` so `.git`/`build`/Gradle caches aren't shipped into the build.

## Layout

```
docker-compose.yml   # the island server service (builds the image below)
Dockerfile           # builds watchdog + forked BentoBox from GitHub, then itzg server
entrypoint.sh        # installs the baked plugins into /data, then starts itzg
server/              # runtime data (gitignored, created on first run)
```
