ARG BASE_SERVER_IMAGE=temporalio/base-server:1.15.12

# Rebuild dockerize with current Go to fix stdlib CVEs (CVE-2025-68121 etc.)
FROM golang:1.25.7-alpine3.22 AS dockerize-builder
RUN apk add --no-cache git
ARG DOCKERIZE_VERSION=v0.9.6
RUN go install github.com/jwilder/dockerize@${DOCKERIZE_VERSION}
RUN cp $(which dockerize) /usr/local/bin/dockerize

FROM ${BASE_SERVER_IMAGE} AS temporal-server
ARG TARGETARCH
ARG TEMPORAL_SHA=unknown
ARG TCTL_SHA=unknown

# Fix OS-level CVEs by upgrading Alpine packages
RUN apk upgrade --no-cache && apk add --no-cache --upgrade \
    'libssl3>=3.5.5-r0' \
    'libcrypto3>=3.5.5-r0' \
    'curl>=8.14.1-r2' \
    'busybox>=1.37.0-r20' \
    'c-ares>=1.34.6-r0'

# Replace old dockerize (Go 1.24.4) with rebuilt version (Go 1.25.7)
COPY --from=dockerize-builder /usr/local/bin/dockerize /usr/local/bin/dockerize

WORKDIR /etc/temporal

ENV TEMPORAL_HOME=/etc/temporal
EXPOSE 6933 6934 6935 6939 7233 7234 7235 7239

# TODO switch WORKDIR to /home/temporal and remove "mkdir" and "chown" calls.
RUN addgroup -g 1000 temporal && \
    adduser -u 1000 -G temporal -D temporal && \
    mkdir /etc/temporal/config && \
    chown -R temporal:temporal /etc/temporal/config
USER temporal

# store component versions in the environment
ENV TEMPORAL_SHA=${TEMPORAL_SHA} \
    TCTL_SHA=${TCTL_SHA}

# binaries
COPY ./build/${TARGETARCH}/tctl \
     ./build/${TARGETARCH}/tctl-authorization-plugin \
     ./build/${TARGETARCH}/temporal-server \
     ./build/${TARGETARCH}/temporal \
     /usr/local/bin/

# configs
COPY ./temporal/config/dynamicconfig/docker.yaml /etc/temporal/config/dynamicconfig/docker.yaml
COPY ./temporal/docker/config_template.yaml /etc/temporal/config/config_template.yaml

# scripts
COPY ./docker/entrypoint.sh \
     ./docker/start-temporal.sh \
     /etc/temporal/

### Server release image ###
FROM temporal-server AS server
ENTRYPOINT ["/etc/temporal/entrypoint.sh"]

### Server auto-setup image ###
##### Admin Tools #####
# This is injected as a context via the bakefile so we don't take it as an ARG
FROM temporaliotest/admin-tools AS admin-tools
FROM temporal-server AS auto-setup

WORKDIR /etc/temporal

# binaries
COPY ./build/${TARGETARCH}/temporal-cassandra-tool \
     ./build/${TARGETARCH}/temporal-sql-tool \
     /usr/local/bin/

# configs
COPY ./temporal/schema /etc/temporal/schema

# scripts
COPY ./docker/entrypoint.sh \
     ./docker/start-temporal.sh \
     ./docker/auto-setup.sh \
     /etc/temporal/

ENTRYPOINT ["/etc/temporal/entrypoint.sh"]
CMD ["autosetup"]
