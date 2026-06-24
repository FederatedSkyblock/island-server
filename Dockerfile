# syntax=docker/dockerfile:1
#
# Island server image. The watchdog and (forked) BentoBox plugins are built from source and baked
# under /dist; entrypoint.sh installs them into the /data bind-mount on boot.
#
# Plugin source defaults to the GitHub repos. For fast local iteration (no push needed) set
# WATCHDOG_SOURCE=local and/or BENTOBOX_SOURCE=local — those build from the ../watchdog / ../BentoBox
# working copies via the `*_local` additional build contexts (see docker-compose.yml). Example:
#     WATCHDOG_SOURCE=local BENTOBOX_SOURCE=local docker compose build
#
# NOTE (remote only): `ADD <url>` is cached by URL, so to pick up new commits on the same branch,
# rebuild with `--no-cache` or pass a commit SHA as the ref (e.g. --build-arg WATCHDOG_REF=<sha>).

ARG WATCHDOG_REPO=FederatedSkyblock/watchdog
ARG WATCHDOG_REF=main
ARG WATCHDOG_SOURCE=remote
ARG BENTOBOX_REPO=FederatedSkyblock/BentoBox
ARG BENTOBOX_REF=develop
ARG BENTOBOX_SOURCE=remote
# BentoBox addons. Not forked, so we pull pinned release jars (compatible with the BentoBox fork:
# BSkyBlock 1.20.0 needs BentoBox >= 3.13.0, Border 4.8.4 needs >= 3.12.0).
ARG BSKYBLOCK_VERSION=1.20.0
ARG BORDER_VERSION=4.8.4

# --- watchdog source: GitHub (default) or the local ../watchdog context ---
FROM eclipse-temurin:25-jdk AS watchdog-remote
ARG WATCHDOG_REPO
ARG WATCHDOG_REF
WORKDIR /src
ADD https://github.com/${WATCHDOG_REPO}/archive/${WATCHDOG_REF}.tar.gz /tmp/src.tgz
RUN tar xzf /tmp/src.tgz --strip-components=1 && rm /tmp/src.tgz

FROM eclipse-temurin:25-jdk AS watchdog-local
WORKDIR /src
COPY --from=watchdog_local . /src

# --- build the watchdog plugin from whichever source was selected (Gradle, JDK 25) ---
FROM watchdog-${WATCHDOG_SOURCE} AS watchdog
RUN --mount=type=cache,target=/root/.gradle,id=gradle-watchdog \
    sh ./gradlew --no-daemon clean shadowJar \
 && mkdir -p /out \
 && cp "$(ls build/libs/watchdog-*-all.jar | head -1)" /out/watchdog.jar

# --- BentoBox source: GitHub (default) or the local ../BentoBox context ---
FROM eclipse-temurin:21-jdk AS bentobox-remote
ARG BENTOBOX_REPO
ARG BENTOBOX_REF
WORKDIR /src
ADD https://github.com/${BENTOBOX_REPO}/archive/${BENTOBOX_REF}.tar.gz /tmp/src.tgz
RUN tar xzf /tmp/src.tgz --strip-components=1 && rm /tmp/src.tgz

FROM eclipse-temurin:21-jdk AS bentobox-local
WORKDIR /src
COPY --from=bentobox_local . /src

# --- build the (forked) BentoBox plugin from whichever source was selected (Gradle, JDK 21,
#     paperweight-userdev: heavy on a cold cache — downloads and remaps Paper; tests skipped) ---
FROM bentobox-${BENTOBOX_SOURCE} AS bentobox
RUN --mount=type=cache,target=/root/.gradle,id=gradle-bentobox \
    GRADLE_OPTS="-Dorg.gradle.jvmargs=-Xmx3g" \
    sh ./gradlew --no-daemon clean shadowJar -x test \
 && ls -la build/libs \
 && mkdir -p /out \
 && cp "$(ls -S build/libs/*.jar | grep -vE -- '-(sources|javadoc)\.jar' | head -1)" /out/BentoBox.jar

# --- final: itzg server + baked plugins/addons under /dist (entrypoint copies them into /data) ---
FROM itzg/minecraft-server:latest
ARG BSKYBLOCK_VERSION
ARG BORDER_VERSION
COPY --from=watchdog /out/watchdog.jar /dist/plugins/watchdog.jar
COPY --from=bentobox /out/BentoBox.jar /dist/plugins/BentoBox.jar
# BentoBox addons (downloaded release jars -> installed into the BentoBox addons dir on boot).
RUN mkdir -p /dist/addons \
 && curl -fsSL -o /dist/addons/BSkyBlock.jar \
    "https://github.com/BentoBoxWorld/BSkyBlock/releases/download/${BSKYBLOCK_VERSION}/BSkyBlock-${BSKYBLOCK_VERSION}.jar" \
 && curl -fsSL -o /dist/addons/Border.jar \
    "https://github.com/BentoBoxWorld/Border/releases/download/${BORDER_VERSION}/Border-${BORDER_VERSION}.jar"
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]
