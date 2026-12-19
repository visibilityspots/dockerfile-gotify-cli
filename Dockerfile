ARG GOLANG_VERSION=1.27.5
ARG ALPINE_VERSION=3.24
ARG UPSTREAM_RELEASE_TAG=v2.4.0
ARG UPSTREAM_COMMIT=1a3712544653db1ca4d12bb52779be80ea152c79
# pinned rather than derived from $(date): the build date is a property of the
# upstream release, not of the day the image happens to be rebuilt
ARG UPSTREAM_BUILD_DATE="July 2026"
# upstream v2.4.0 pins golang.org/x/crypto v0.54.0, which Trivy flags
# (CVE-2026-56854 high, CVE-2026-56855, CVE-2026-78662); bump it at build time
ARG XCRYPTO_VERSION=v0.60.0
# upstream v2.4.0 pins golang.org/x/net v0.58.0, which Trivy flags
# (CVE-2026-78659, -78660, -78663, -78669 high, -97032, -97044, -97047);
# bump it the same way
ARG XNET_VERSION=v0.64.0
# upstream v2.4.0 pins go.opentelemetry.io/otel* v1.44.0, which Trivy flags
# (CVE-2026-128085 in otel/trace); otel, trace and metric must move together
ARG OTEL_VERSION=v1.47.0
# upstream v2.4.0 pins the go-openapi/swag/* modules at v0.27.0, which Trivy flags
# (CVE-2026-85280 in swag/yamlutils); the swag submodules move together
ARG SWAG_VERSION=v0.27.3

FROM golang:${GOLANG_VERSION}-alpine${ALPINE_VERSION} AS gobuild
ARG GOLANG_VERSION
ARG ALPINE_VERSION
ARG UPSTREAM_RELEASE_TAG
ARG UPSTREAM_COMMIT
ARG UPSTREAM_BUILD_DATE
ARG XCRYPTO_VERSION
ARG XNET_VERSION
ARG OTEL_VERSION
ARG SWAG_VERSION

WORKDIR /tmp

RUN apk add --no-cache gcc build-base curl tar && \
    mkdir release && \
    curl -L "https://github.com/gotify/cli/archive/refs/tags/${UPSTREAM_RELEASE_TAG}.tar.gz" | tar xvz --strip 1 -C ./release

WORKDIR /tmp/release

RUN go get golang.org/x/crypto@${XCRYPTO_VERSION} golang.org/x/net@${XNET_VERSION} \
      go.opentelemetry.io/otel@${OTEL_VERSION} go.opentelemetry.io/otel/trace@${OTEL_VERSION} \
      go.opentelemetry.io/otel/metric@${OTEL_VERSION} \
      $(go list -m all | awk -v v="${SWAG_VERSION}" '$1 ~ /^github.com\/go-openapi\/swag/ {print $1 "@" v}')

RUN go build -ldflags="-X 'main.Version=$UPSTREAM_RELEASE_TAG' -X 'main.Commit=$UPSTREAM_COMMIT' -X 'main.BuildDate=$UPSTREAM_BUILD_DATE'" -a -o gotify

FROM alpine:${ALPINE_VERSION}

ARG GOLANG_VERSION
ARG ALPINE_VERSION

# the alpine image lags behind its own package repo; pull in security fixes
# that are already released (e.g. zlib CVE-2026-85091) instead of waiting for it
RUN apk upgrade --no-cache && adduser -S gotify

COPY --from=gobuild /tmp/release/gotify /usr/local/bin/gotify

USER gotify

WORKDIR /home/gotify

ENTRYPOINT ["/usr/local/bin/gotify"]
