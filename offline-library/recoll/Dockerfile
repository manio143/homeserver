FROM debian:bookworm-slim@sha256:8fc23199a66929a35c183c2592c022cd5a99f07fd512fc0e1b9cee4b7329fe2c

# RECOLL_DATADIR must NOT be set: in recoll 1.34 it is the installed
# share dir (/usr/share/recoll, with examples/recoll.conf), not the
# index dir. Unset, it auto-detects /usr/share/recoll. The index dir
# is dbdir in recoll.conf.
ENV DEBIAN_FRONTEND=noninteractive \
    RECOLL_CONFDIR=/etc/recoll

# recoll-webui pinned by commit; checksum computed 2026-12-29 from
# the framagit archive (no checksum published upstream).
ARG WEBUI_COMMIT=3c33e6010162eee8293dd368f30d60d786a1db03
ARG WEBUI_SHA256=e9393d25304eadaf5c710cc53d6bc44b003147a49a20aa93d7c33caf9b0c7f8d

# python3-waitress pinned to the 2.1.2-2 series with a wildcard: the exact
# 2.1.2-2 build was superseded by the bookworm security update
# 2.1.2-2+deb12u1, so an exact pin now fails apt-get with exit 100.
RUN apt-get update && apt-get install -y --no-install-recommends \
      recoll=1.34.3-1 recollcmd=1.34.3-1 python3-recoll=1.34.3-1 \
      "python3-waitress=2.1.2-2*" poppler-utils antiword odt2txt unzip file \
      unrtf libimage-exiftool-perl python3-mutagen \
    aspell=0.60.8-4* aspell-en=2020.12.07-0* \
      python3-lxml=4.9.2-1* \
      ca-certificates curl util-linux \
 && rm -rf /var/lib/apt/lists/*

RUN groupadd --gid 1000 recoll && useradd --uid 1000 --gid 1000 --create-home --home-dir /home/recoll recoll \
 && mkdir -p /etc/recoll /var/lib/recoll /opt/recoll-webui /home/recoll/.config \
 && chown -R 1000:1000 /var/lib/recoll /home/recoll

RUN curl -fsSL "https://framagit.org/medoc92/recollwebui/-/archive/${WEBUI_COMMIT}/recollwebui-${WEBUI_COMMIT}.tar.gz" -o /tmp/webui.tar.gz \
 && echo "${WEBUI_SHA256}  /tmp/webui.tar.gz" | sha256sum -c - \
 && tar -xzf /tmp/webui.tar.gz -C /opt/recoll-webui --strip-components=1 \
 && rm /tmp/webui.tar.gz

COPY recoll.conf /etc/recoll/recoll.conf
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
# recollindex writes support files (mimeview, missing, ptrans,
# index.pid) into the confdir on first run, so the directory itself
# must be writable by uid 1000 — not just the conf file.
RUN chmod +x /usr/local/bin/entrypoint.sh && chown -R 1000:1000 /etc/recoll

USER 1000:1000
WORKDIR /opt/recoll-webui
EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]