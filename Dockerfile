FROM postgres:17-bookworm
ARG WALG=v3.0.10
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl && \
    cd /tmp && f=wal-g-pg-22.04-amd64.tar.gz && \
    curl -sfLO "https://github.com/wal-g/wal-g/releases/download/$WALG/$f" && \
    curl -sfLO "https://github.com/wal-g/wal-g/releases/download/$WALG/$f.sha256" && \
    sha256sum -c "$f.sha256" && tar -xzf "$f" && \
    install -m 755 wal-g-pg-22.04-amd64 /usr/local/bin/wal-g && \
    apt-get purge -y curl && apt-get autoremove -y && rm -rf /tmp/* /var/lib/apt/lists/* && \
    install -d -o postgres -g postgres /archive
ENV WALG_FILE_PREFIX=/archive WALG_COMPRESSION_METHOD=zstd PGHOST=/var/run/postgresql PGUSER=postgres
