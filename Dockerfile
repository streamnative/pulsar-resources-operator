# Copyright 2024 StreamNative
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
# http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# Build the manager binary. Base images are pinned by the digest of their multi-arch index; update the tag and
# digest together (docker buildx imagetools inspect <image>:<tag>).
# The builder runs on the build host's platform and cross-compiles the manager for the target platform, so a
# multi-platform build (docker buildx build --platform linux/amd64,linux/arm64) gives each image its own binary.
FROM --platform=$BUILDPLATFORM golang:1.26.10-alpine3.23@sha256:78e7f1e419545bc4b8b5ee8a40a99ddb5df1216d38681dbab2eeb1fdb2427f43 AS builder

ARG ACCESS_TOKEN="none"

RUN go env -w GOPRIVATE=github.com/streamnative \
    && apk add --no-cache ca-certificates git \
    && git config --global url."https://${ACCESS_TOKEN}:@github.com/".insteadOf "https://github.com/"

WORKDIR /workspace
# Copy the Go Modules manifests
COPY go.mod go.mod
COPY go.sum go.sum
# cache deps before building and copying source so that we don't need to re-download as much
# and so that source changes don't invalidate our downloaded layer
ENV GOTOOLCHAIN=auto
RUN go mod download

# Copy the go source
COPY main.go main.go
COPY api/ api/
COPY controllers/ controllers/
COPY pkg/ pkg/

# Build for the target platform (set by BuildKit, e.g. linux/arm64 -> TARGETOS=linux TARGETARCH=arm64)
ARG TARGETOS TARGETARCH
RUN CGO_ENABLED=0 GOOS=${TARGETOS} GOARCH=${TARGETARCH} GO111MODULE=on go build -a -o manager main.go

# Package the manager with the distribution's current CA trust store.
FROM alpine:3.23@sha256:469c9ea410b9215eaee7976ba6c0639039b444be8e5d638f7abbada189971eb2 AS runtime

# Upgrade all packages to get latest versions with security fixes
RUN apk upgrade --no-cache \
    && apk add --no-cache --upgrade \
      'ca-certificates>=20261020-r0' 'ca-certificates-bundle>=20261020-r0' \
    && update-ca-certificates

FROM runtime
WORKDIR /
COPY --from=builder /workspace/manager .
USER 65532:65532

ENTRYPOINT ["/manager"]
