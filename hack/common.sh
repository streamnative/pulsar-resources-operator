#!/usr/bin/env bash
#
# Licensed to the Apache Software Foundation (ASF) under one
# or more contributor license agreements.  See the NOTICE file
# distributed with this work for additional information
# regarding copyright ownership.  The ASF licenses this file
# to you under the Apache License, Version 2.0 (the
# "License"); you may not use this file except in compliance
# with the License.  You may obtain a copy of the License at
#
#   http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing,
# software distributed under the License is distributed on an
# "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
# KIND, either express or implied.  See the License for the
# specific language governing permissions and limitations
# under the License.
#

if [ -z "$PULSAR_CHART_HOME" ]; then
    echo "error: PULSAR_CHART_HOME should be initialized"
    exit 1
fi

OUTPUT=${PULSAR_CHART_HOME}/output
OUTPUT_BIN=${OUTPUT}/bin
KUBECTL_VERSION=1.19.11
KUBECTL_BIN=$OUTPUT_BIN/kubectl
HELM_BIN=$OUTPUT_BIN/helm
HELM_VERSION=3.0.1
# shellcheck disable=SC2034 # used by kind-cluster-build.sh
KIND_VERSION=0.10.0
CR_BIN=$OUTPUT_BIN/cr
CR_VERSION=1.4.0

# SHA-256 of each download, from the checksums the projects publish:
#   kubectl: https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/linux/amd64/kubectl.sha256
#   helm:    https://get.helm.sh/helm-v${HELM_VERSION}-linux-amd64.tar.gz.sha256
#   cr:      https://github.com/helm/chart-releaser/releases/download/v${CR_VERSION}/checksums.txt
# Only linux/amd64 is pinned; other platforms fail instead of running an unverified binary.
# shellcheck disable=SC2034 # read via ${!var} in hack::download_verified
KUBECTL_SHA256_linux_amd64=10b3bb2526b47f52be9f39cee6e42f8b30acc5b415e7bb7b446500bb41a6fd03
# shellcheck disable=SC2034 # read via ${!var} in hack::download_verified
HELM_SHA256_linux_amd64=6de3337bb7683fd62f915d156cfc13c1cf73dc183bd39f2fb4644498c7595805
# shellcheck disable=SC2034 # read via ${!var} in hack::download_verified
CR_SHA256_linux_amd64=6449c52bc7568d6e345667a3ceea826db2ac04e7eec9a68b5c3b4673e21e5d6a

test -d "$OUTPUT_BIN" || mkdir -p "$OUTPUT_BIN"

ARCH=""
hack::discoverArch() {
  ARCH=$(uname -m)
  case $ARCH in
    x86) ARCH="386";;
    x86_64) ARCH="amd64";;
    i686) ARCH="386";;
    i386) ARCH="386";;
  esac
}

hack::discoverArch
OS=$(echo `uname`|tr '[:upper:]' '[:lower:]')

# hack::download_verified URL DEST NAME downloads URL to DEST and checks it
# against the pinned ${NAME}_SHA256_${OS}_${ARCH}. It exits the script if no
# hash is pinned for this platform, the download fails, or the hash differs.
function hack::download_verified() {
    local url=$1 dest=$2 var="${3}_SHA256_${OS}_${ARCH}"
    local sha256=${!var:-}
    if [[ -z "$sha256" ]]; then
        echo "error: no pinned SHA-256 for ${url##*/} on ${OS}/${ARCH}" >&2
        exit 1
    fi
    if ! curl --fail --retry 10 -sSL -o "$dest" "$url"; then
        echo "error: failed to download $url" >&2
        rm -f "$dest"
        exit 1
    fi
    if ! echo "${sha256}  ${dest}" | sha256sum --check --strict; then
        echo "error: SHA-256 mismatch for $url" >&2
        rm -f "$dest"
        exit 1
    fi
}

function hack::verify_kubectl() {
    if test -x "$KUBECTL_BIN"; then
        [[ "$($KUBECTL_BIN version --client --short | grep -o -E '[0-9]+\.[0-9]+\.[0-9]+')" == "$KUBECTL_VERSION" ]]
        return
    fi
    return 1
}

function hack::ensure_kubectl() {
    if hack::verify_kubectl; then
        return 0
    fi
    echo "Installing kubectl v$KUBECTL_VERSION..."
    local tmpfile
    tmpfile=$(mktemp)
    hack::download_verified "https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/${OS}/${ARCH}/kubectl" "$tmpfile" KUBECTL
    mv "$tmpfile" "$KUBECTL_BIN"
    chmod +x "$KUBECTL_BIN"
}

function hack::verify_helm() {
    if test -x "$HELM_BIN"; then
        local v=$($HELM_BIN version --short --client | grep -o -E '[0-9]+\.[0-9]+\.[0-9]+')
        [[ "$v" == "$HELM_VERSION" ]]
        return
    fi
    return 1
}

function hack::ensure_helm() {
    if hack::verify_helm; then
        return 0
    fi
    echo "Installing helm v$HELM_VERSION..."
    local tmpfile
    tmpfile=$(mktemp)
    hack::download_verified "https://get.helm.sh/helm-v${HELM_VERSION}-${OS}-${ARCH}.tar.gz" "$tmpfile" HELM
    tar --strip-components 1 -C "$OUTPUT_BIN" -zxf "$tmpfile" "${OS}-${ARCH}/helm"
    rm -f "$tmpfile"
}

# hack::version_ge "$v1" "$v2" checks whether "v1" is greater or equal to "v2"
function hack::version_ge() {
    [ "$(printf '%s\n' "$1" "$2" | sort -V | head -n1)" = "$2" ]
}

function hack::verify_cr() {
    if test -x "$CR_BIN"; then
        return
    fi
    return 1
}

function hack::ensure_cr() {
    if hack::verify_cr; then
        $CR_BIN version
        return 0
    fi
    echo "Installing chart-releaser ${CR_VERSION} ..."
    local tmpfile
    tmpfile=$(mktemp)
    hack::download_verified "https://github.com/helm/chart-releaser/releases/download/v${CR_VERSION}/chart-releaser_${CR_VERSION}_${OS}_${ARCH}.tar.gz" "$tmpfile" CR
    tar -xzf "$tmpfile" -C "$OUTPUT_BIN" cr
    rm -f "$tmpfile"
    chmod +x "$CR_BIN"
    $CR_BIN version
}
