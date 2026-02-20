ARG BASE_ADMIN_TOOLS_IMAGE=temporalio/base-admin-tools:1.12.12

# This is injected as a context via the bakefile so we don't take it as an ARG
FROM temporaliotest/server AS server

FROM ${BASE_ADMIN_TOOLS_IMAGE} AS temporal-admin-tools
ARG TARGETARCH

# Fix OS-level CVEs by upgrading Alpine packages
RUN apk upgrade --no-cache && apk add --no-cache --upgrade \
    'libssl3>=3.5.5-r0' \
    'libcrypto3>=3.5.5-r0' \
    'curl>=8.14.1-r2' \
    'libcurl>=8.14.1-r2' \
    'busybox>=1.37.0-r20' \
    'c-ares>=1.34.6-r0' \
    'expat>=2.7.4-r0' \
    'libexpat>=2.7.4-r0' \
    'jq>=1.8.1-r0' \
    'libpq>=17.8-r0' \
    'postgresql17-client>=17.8-r0' \
    'sqlite-libs>=3.49.2-r1'

# Copy admin tool binaries
COPY ./build/${TARGETARCH}/tctl /usr/local/bin/
COPY ./build/${TARGETARCH}/tctl-authorization-plugin /usr/local/bin/
COPY ./build/${TARGETARCH}/temporal /usr/local/bin/
COPY ./build/${TARGETARCH}/temporal-cassandra-tool /usr/local/bin/
COPY ./build/${TARGETARCH}/temporal-sql-tool /usr/local/bin/
COPY ./build/${TARGETARCH}/tdbg /usr/local/bin/

# Copy schema files
COPY ./temporal/schema /etc/temporal/schema

# Alpine has a /etc/bash/bashrc that sources all files named /etc/bash/*.sh for
# interactive shells, so we can add completion logic in /etc/bash/temporal-completion.sh
# Completion for temporal depends on the bash-completion package.
RUN apk add --no-cache bash-completion && \
    temporal completion bash > /etc/bash/temporal-completion.sh && \
    addgroup -g 1000 temporal && \
    adduser -u 1000 -G temporal -D temporal

USER temporal
WORKDIR /etc/temporal

# Keep the container running.
ENTRYPOINT ["tini", "--", "sleep", "infinity"]
