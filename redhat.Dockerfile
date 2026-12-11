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

RUN apk add --no-cache ca-certificates git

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


# Use ubi image as the base image which is required by the red hat certification.
# Base on the image size, the order is ubi > ubi-minimal > ubi-micro.
# https://access.redhat.com/documentation/en-us/red_hat_software_certification/8.45/html/red_hat_openshift_software_certification_policy_guide/assembly-requirements-for-container-images_openshift-sw-cert-policy-introduction#con-image-metadata-requirements_openshift-sw-cert-policy-container-images
FROM registry.access.redhat.com/ubi8/ubi-minimal:8.10@sha256:732ff27c1d7fcb9e94a7cc828efaa9c71d4c0345929bf566952a70a309b2aea9

ARG VERSION

LABEL name="pulsar-resources-operator" \
    vendor="StreamNative, Inc." \
    maintainer="StreamNative, Inc." \
    version="${VERSION}" \
    release="${VERSION}" \
    summary="The Pulsar Resources Operator provides a declarative way to manage the pulsar resources on a Kubernetes cluster." \
    description="The Pulsar Resources Operator provides full lifecycle management for the following Pulsar resources, including creation, update, and deletion."
WORKDIR /
COPY --from=builder /workspace/manager .
COPY LICENSE /licenses/LICENSE
USER 1001

ENTRYPOINT ["/manager"]
