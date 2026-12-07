#!/bin/sh
# Starts the Google Cloud Pub/Sub emulator in Docker on localhost:18085 and creates the topics the Pub/Sub test page
# (/admin/developer/pubsub-test) uses, each with a "<topic>-local" pull subscription. Point the app at it with
# PUBSUB_EMULATOR_HOST=localhost:18085 in .env. Safe to rerun: an existing container, topic or subscription is reused.
# The emulator keeps everything in memory, so `docker rm -f exol-pubsub-emulator` (or a Docker restart) clears it.
#
# Usage: pnpm pubsub:emulator [topic ...]   (default: reforged_exol_partner_hub_test)
set -eu

container=exol-pubsub-emulator
image=gcr.io/google.com/cloudsdktool/google-cloud-cli:emulators
port="${PUBSUB_EMULATOR_PORT:-18085}"
host="localhost:$port"

# Topics live under the app's own project, so the page builds the same paths it does against real Pub/Sub.
project="${GOOGLE_CLOUD_PROJECT:-}"
if [ -z "$project" ] && [ -f .env ]; then
  project=$(sed -n 's/^GOOGLE_CLOUD_PROJECT=//p' .env | tail -1 | tr -d '"')
fi
project="${project:-local-project}"

if [ "$#" -eq 0 ]; then
  set -- reforged_exol_partner_hub_test
fi

if [ -z "$(docker ps -q --filter "name=^${container}\$")" ]; then
  docker rm -f "$container" >/dev/null 2>&1 || true
  echo "Starting the Pub/Sub emulator ($image) on $host"
  docker run -d --name "$container" -p "$port:8085" "$image" \
    gcloud beta emulators pubsub start --host-port=0.0.0.0:8085 --project="$project" >/dev/null
fi

printf 'Waiting for the emulator'
tries=0
until curl -sf "http://$host/" >/dev/null 2>&1; do
  tries=$((tries + 1))
  if [ "$tries" -gt 60 ]; then
    echo
    echo "The emulator did not answer on $host; see: docker logs $container" >&2
    exit 1
  fi
  printf '.'
  sleep 1
done
echo

# PUT creates; 409 means it already exists.
create() {
  status=$(curl -s -o /dev/null -w '%{http_code}' -X PUT -H 'Content-Type: application/json' -d "$2" "http://$host/v1/$1")
  case "$status" in
    200) echo "Created $1" ;;
    409) echo "Exists  $1" ;;
    *)
      echo "Failed to create $1 (HTTP $status)" >&2
      exit 1
      ;;
  esac
}

for topic in "$@"; do
  create "projects/$project/topics/$topic" '{}'
  create "projects/$project/subscriptions/$topic-local" "{\"topic\":\"projects/$project/topics/$topic\"}"
done

echo "Ready. Set PUBSUB_EMULATOR_HOST=$host in .env to use it."
