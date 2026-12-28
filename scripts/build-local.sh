#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CACHE_DIR="${ROOT_DIR}/.cache/libs"
DIST_DIR="${ROOT_DIR}/dist"
STAGE_DIR="$(mktemp -d)"
ZIP_PATH="${DIST_DIR}/HearthCore-local.zip"

cleanup() {
    rm -rf "${STAGE_DIR}"
}
trap cleanup EXIT

mkdir -p "${CACHE_DIR}" "${DIST_DIR}"

fetch_lib() {
    local name="$1"
    local file="$2"
    local url="$3"
    local dest_dir="${CACHE_DIR}/${name}"
    local dest_file="${dest_dir}/${file}"

    if [[ ! -f "${dest_file}" ]]; then
        echo "Fetching ${name}/${file}..."
        mkdir -p "${dest_dir}"
        curl -fsSL "${url}" -o "${dest_file}"
    fi
}

fetch_lib "LibStub" "LibStub.lua" "https://repos.wowace.com/wow/libstub/tags/1.0/LibStub.lua"
fetch_lib "CallbackHandler-1.0" "CallbackHandler-1.0.lua" "https://repos.wowace.com/wow/callbackhandler/trunk/CallbackHandler-1.0/CallbackHandler-1.0.lua"
fetch_lib "LibDataBroker-1.1" "LibDataBroker-1.1.lua" "https://raw.githubusercontent.com/tekkub/libdatabroker-1-1/master/LibDataBroker-1.1.lua"
fetch_lib "LibDBIcon-1.0" "LibDBIcon-1.0.lua" "https://repos.wowace.com/wow/libdbicon-1-0/trunk/LibDBIcon-1.0/LibDBIcon-1.0.lua"

# Stage HearthCore (core addon)
mkdir -p "${STAGE_DIR}/HearthCore/Core" "${STAGE_DIR}/HearthCore/Libs"
cp "${ROOT_DIR}/HearthCore.toc" "${STAGE_DIR}/HearthCore/"
cp "${ROOT_DIR}/LICENSE" "${STAGE_DIR}/HearthCore/"
cp "${ROOT_DIR}/Core/"*.lua "${STAGE_DIR}/HearthCore/Core/"
cp "${ROOT_DIR}/Libs/embeds.xml" "${STAGE_DIR}/HearthCore/Libs/"
cp -R "${CACHE_DIR}/"* "${STAGE_DIR}/HearthCore/Libs/"

# Stage modular sub-addons
cp -R "${ROOT_DIR}/HearthCore_Minimap" "${STAGE_DIR}/HearthCore_Minimap"
cp -R "${ROOT_DIR}/HearthCore_Chat" "${STAGE_DIR}/HearthCore_Chat"
cp -R "${ROOT_DIR}/HearthCore_BiS" "${STAGE_DIR}/HearthCore_BiS"
cp -R "${ROOT_DIR}/HearthCore_BiS_Data" "${STAGE_DIR}/HearthCore_BiS_Data"
cp -R "${ROOT_DIR}/HearthCore_Export" "${STAGE_DIR}/HearthCore_Export"
cp -R "${ROOT_DIR}/HearthCore_Loot" "${STAGE_DIR}/HearthCore_Loot"

# Replace @project-version@ token for local builds
for toc in \
    "${STAGE_DIR}/HearthCore/HearthCore.toc" \
    "${STAGE_DIR}/HearthCore_Minimap/HearthCore_Minimap.toc" \
    "${STAGE_DIR}/HearthCore_Chat/HearthCore_Chat.toc" \
    "${STAGE_DIR}/HearthCore_BiS/HearthCore_BiS.toc" \
    "${STAGE_DIR}/HearthCore_BiS_Data/HearthCore_BiS_Data.toc" \
    "${STAGE_DIR}/HearthCore_Export/HearthCore_Export.toc" \
    "${STAGE_DIR}/HearthCore_Loot/HearthCore_Loot.toc"; do
    sed -i.bak 's/@project-version@/local-dev/g' "${toc}"
    rm -f "${toc}.bak"
done

rm -f "${ZIP_PATH}"
(
    cd "${STAGE_DIR}"
    zip -rq "${ZIP_PATH}" HearthCore HearthCore_Minimap HearthCore_Chat HearthCore_BiS HearthCore_BiS_Data HearthCore_Export HearthCore_Loot
)

echo "Built local package: ${ZIP_PATH}"
