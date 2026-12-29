#!/usr/bin/env bash
# Chuẩn bị dữ liệu bản đồ Việt Nam cho OSRM (chạy một lần, cần Docker; xử lý cần vài GB RAM).
set -euo pipefail
cd "$(dirname "$0")" && mkdir -p data && cd data
[ -f vietnam-latest.osm.pbf ] || curl -LO https://download.geofabrik.de/asia/vietnam-latest.osm.pbf
IMG=ghcr.io/project-osrm/osrm-backend
docker run --rm -v "$PWD:/data" $IMG osrm-extract -p /opt/car.lua /data/vietnam-latest.osm.pbf
docker run --rm -v "$PWD:/data" $IMG osrm-partition /data/vietnam-latest.osrm
docker run --rm -v "$PWD:/data" $IMG osrm-customize /data/vietnam-latest.osrm
echo "Xong. Chạy: docker compose up -d. Rồi đặt VITE_OSRM_URL=https://<tên-miền> cho web và build lại."
