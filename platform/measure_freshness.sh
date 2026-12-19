#!/usr/bin/env bash
# Measures how fresh the deployed platform is. Run in Cloud Shell after
# `terraform apply` in platform/. It sends about 6 minutes of ocean events
# (2 a second, 5% duplicates), checks 15 times how far BigQuery is behind
# the newest event, then counts rows, duplicates and archive files.
# Results go to ~/freshness-results.txt. Run `terraform destroy` afterwards.
set -e
PROJECT_ID=$(gcloud config get-value project 2>/dev/null)
TOPIC="projects/${PROJECT_ID}/topics/ocean-events"
OUT=~/freshness-results.txt; : > "$OUT"
echo "Sending ocean events for about 6 minutes..."
( cd ~/cloud-computing-srh/event-generator && python3 -m generator stream --mode ocean --sink pubsub --pubsub-topic "$TOPIC" --rate 2 --count 760 --duplicates 0.05 --schema v1 > /dev/null 2>&1 ) &
GEN=$!
sleep 40
for i in $(seq 1 15); do
  S=$(bq query --quiet --use_legacy_sql=false --format=csv "SELECT TIMESTAMP_DIFF(CURRENT_TIMESTAMP(), MAX(TIMESTAMP(JSON_VALUE(data, '\$.event_time'))), SECOND) FROM freight.ocean_events_raw WHERE publish_time > TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 HOUR)" | tail -1)
  echo "check $i: $S seconds behind" | tee -a "$OUT"
  sleep 20
done
wait $GEN || true
echo "----" | tee -a "$OUT"
grep -o '[0-9]* seconds' "$OUT" | cut -d' ' -f1 | sort -n | awk '{a[NR]=$1} END {print "checks: " NR ", best: " a[1] " s, median: " a[int((NR+1)/2)] " s, worst: " a[NR] " s"}' | tee -a "$OUT"
bq query --quiet --use_legacy_sql=false --format=pretty "SELECT COUNT(*) AS rows_in_bigquery, COUNT(DISTINCT JSON_VALUE(data, '\$.event_id')) AS distinct_events FROM freight.ocean_events_raw" | tee -a "$OUT"
bq query --quiet --use_legacy_sql=false --format=pretty "SELECT COUNT(*) AS rows_after_dedup FROM freight.ocean_events_clean" | tee -a "$OUT"
echo "Archive files:" | tee -a "$OUT"; gcloud storage ls "gs://${PROJECT_ID}-raw/ocean-events/**" 2>/dev/null | wc -l | tee -a "$OUT"
