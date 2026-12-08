#!/usr/bin/env bash
# Download and build self-hosted OSRM routing graph for all of Bangladesh (64 districts).
# Usage:
#   cd experiments/website/v1
#   bash scripts/setup-osrm-bd.sh
#
# Requirements: Docker + curl

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
DATA_DIR="${OSRM_DATA_DIR:-/var/lib/hiways-osrm}"
PROFILE_DIR="${ROOT_DIR}/osrm"
OSRM_IMAGE="${OSRM_IMAGE:-osrm/osrm-backend:latest}"
PBF_URL="https://download.geofabrik.de/asia/bangladesh-latest.osm.pbf"
PBF_FILE="${DATA_DIR}/bangladesh-latest.osm.pbf"

mkdir -p "${DATA_DIR}"

echo "==> [1/4] Downloading Bangladesh OpenStreetMap extract (~90-120 MB)..."
curl -fL --progress-bar "${PBF_URL}" -o "${PBF_FILE}"

echo "==> [2/4] Extracting Bangladesh road network with custom HiWayS profile (bd_car.lua)..."
docker run --rm -t \
  -v "${DATA_DIR}:/data" \
  -v "${PROFILE_DIR}:/profiles:ro" \
  "${OSRM_IMAGE}" \
  osrm-extract -p /profiles/bd_car.lua /data/bangladesh-latest.osm.pbf

echo "==> [3/4] Partitioning road graph (MLD algorithm)..."
docker run --rm -t \
  -v "${DATA_DIR}:/data" \
  "${OSRM_IMAGE}" \
  osrm-partition /data/bangladesh-latest.osrm

echo "==> [4/4] Customizing road graph..."
docker run --rm -t \
  -v "${DATA_DIR}:/data" \
  "${OSRM_IMAGE}" \
  osrm-customize /data/bangladesh-latest.osrm

echo ""
echo "OSRM Bangladesh graph ready in: ${DATA_DIR}"
echo "Start OSRM now with:"
echo "  docker compose up -d osrm"
echo "Test multi-route Dhaka -> Chattogram:"
echo "  curl -s 'http://localhost:5000/route/v1/driving/90.4125,23.8103;91.7832,22.3569?alternatives=3&overview=simplified&geometries=geojson' | head -c 300"
