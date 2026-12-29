#!/usr/bin/env bash
#
# run-campaign.sh - automate the LOCAL GoPhish demo campaign end-to-end via the REST API.
#
# SAFE / LOCAL ONLY. This talks to the Docker stack in this folder (docker-compose.yml):
#   - GoPhish admin/API : https://127.0.0.1:3333  (self-signed TLS -> curl -k)
#   - phish server      : http://localhost:8080   (via the phish-proxy sidecar)
#   - Mailpit SMTP sink : mailpit:1025            (nothing leaves the machine)
# It uses fictional data only. Do NOT point it at anything you are not authorized to test.
#
# What it does (idempotent - safe to re-run):
#   1. Preflight (tools, API key, stack reachable, demo assets present)
#   2. Optionally deletes any prior objects with the same names (clean re-run)
#   3. Creates: Sending Profile -> Landing Page -> Email Template -> Group -> Campaign
#   4. Launches the campaign (GoPhish emails the fictional target into Mailpit)
#   5. Optionally SIMULATES the victim (click + credential submit) so the timeline advances
#   6. Prints the campaign summary (Sent / Clicked / Submitted)
#
# Usage:
#   export GOPHISH_API_KEY="<your key>"     # Admin UI -> Settings -> API key (or Account Settings)
#   ./run-campaign.sh                        # create + launch + simulate victim + summary
#   ./run-campaign.sh --no-simulate          # create + launch only (you play the victim by hand)
#   ./run-campaign.sh --clean                # delete the demo objects and exit
#   ./run-campaign.sh -h                     # help
#
# Requires: bash, curl, jq. Get the API key once from the running stack:
#   Grab the admin password:  docker compose logs gophish | grep -i "please login"
#   then log in at https://127.0.0.1:3333 and copy the API key from Settings.
#
set -euo pipefail

# ---------- Config (override via env) ----------
ADMIN_URL="${GOPHISH_ADMIN_URL:-https://127.0.0.1:3333}"
PHISH_URL="${GOPHISH_PHISH_URL:-http://localhost:8080}"
API_KEY="${GOPHISH_API_KEY:-}"
API_KEY="b9acf70429a4a755c7c8311229971ea9c04d1a919e2b713a65577cf0d5dac376"
ASSET_DIR="${ASSET_DIR:-demo-assets}"
LANDING_HTML="${LANDING_HTML:-$ASSET_DIR/landing-page.html}"
EMAIL_HTML="${EMAIL_HTML:-$ASSET_DIR/email-template.html}"

# Object names - kept STABLE so re-runs replace cleanly rather than pile up duplicates.
SP_NAME="Local Mailpit"
LP_NAME="Acme Verify (demo)"
TPL_NAME="Mailbox Full Lure (demo)"
GRP_NAME="Demo Targets"
CAMPAIGN_NAME="Awareness Demo"

# Fictional target + sender (all invented).
T_FIRST="Alex"; T_LAST="Rivera"; T_EMAIL="alex@demo.example"; T_POS="Finance"
FROM_ADDR="it-support@company.com"
SMTP_HOST="mailpit:1025"
SUBJECT="Action Required: Your Mailbox Is Almost Full"
FAKE_PASSWORD="FakePassw0rd!"

SIMULATE=1
CLEAN_ONLY=0

# ---------- Small helpers ----------
log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '  \033[1;32mok\033[0m %s\n' "$*"; }
warn() { printf '  \033[1;33m!!\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

usage() { sed -n '2,32p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }

# api METHOD PATH [JSON_BODY] -> prints response body
api() {
  local method="$1" path="$2" body="${3:-}"
  if [[ -n "$body" ]]; then
    curl -sk -X "$method" "$ADMIN_URL$path" \
      -H "Authorization: Bearer $API_KEY" \
      -H "Content-Type: application/json" \
      --data "$body"
  else
    curl -sk -X "$method" "$ADMIN_URL$path" \
      -H "Authorization: Bearer $API_KEY"
  fi
}

# delete_by_name COLLECTION NAME  (collections: campaigns groups templates pages smtp)
delete_by_name() {
  local coll="$1" name="$2" ids id
  ids=$(api GET "/api/$coll/" | jq -r --arg n "$name" '.[]? | select(.name==$n) | .id') || return 0
  for id in $ids; do
    [[ -n "$id" && "$id" != "null" ]] || continue
    api DELETE "/api/$coll/$id" >/dev/null || true
    ok "removed existing $coll '$name' (id $id)"
  done
}

# create COLLECTION JSON HUMAN_LABEL -> echoes the new object id, or dies with the API message
create() {
  local coll="$1" payload="$2" label="$3" resp id
  resp=$(api POST "/api/$coll/" "$payload")
  id=$(echo "$resp" | jq -r '.id // empty')
  if [[ -z "$id" || "$id" == "0" ]]; then
    die "failed to create $label: $(echo "$resp" | jq -r '.message // .' 2>/dev/null || echo "$resp")"
  fi
  ok "$label created (id $id)"
  echo "$id"
}

# ---------- Parse args ----------
while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-simulate) SIMULATE=0 ;;
    --clean)       CLEAN_ONLY=1 ;;
    -h|--help)     usage ;;
    *) die "unknown argument: $1 (try -h)" ;;
  esac
  shift
done

# ---------- Preflight ----------
log "Preflight"
command -v curl >/dev/null || die "curl not found"
command -v jq   >/dev/null || die "jq not found (brew install jq)"
[[ -n "$API_KEY" ]] || die "GOPHISH_API_KEY is not set. Get it from the Admin UI (Settings) and: export GOPHISH_API_KEY=..."

# Is the admin API reachable and is the key valid?
code=$(curl -sk -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $API_KEY" "$ADMIN_URL/api/campaigns/" || true)
case "$code" in
  200) ok "admin API reachable and API key accepted" ;;
  401|403) die "API key rejected (HTTP $code). Re-copy it from the Admin UI." ;;
  000) die "cannot reach $ADMIN_URL - is the stack up?  docker compose up -d" ;;
  *)   die "unexpected response from admin API (HTTP $code)" ;;
esac

# ---------- Clean mode ----------
# Always delete in dependency order (campaign first - it references the others).
clean() {
  log "Removing any existing demo objects"
  delete_by_name campaigns "$CAMPAIGN_NAME"
  delete_by_name groups    "$GRP_NAME"
  delete_by_name templates "$TPL_NAME"
  delete_by_name pages     "$LP_NAME"
  delete_by_name smtp      "$SP_NAME"
}

if [[ "$CLEAN_ONLY" -eq 1 ]]; then
  clean
  log "Clean complete."
  exit 0
fi

[[ -f "$LANDING_HTML" ]] || die "landing page not found: $LANDING_HTML"
[[ -f "$EMAIL_HTML"   ]] || die "email template not found: $EMAIL_HTML"
grep -q '{{.URL}}' "$EMAIL_HTML" || warn "email template has no {{.URL}} placeholder - clicks won't be tracked"

# ---------- Build + create objects ----------
clean   # ensure a clean slate so this run is idempotent

log "Creating campaign objects"

# 1) Sending Profile (SMTP) -> Mailpit sink
sp_payload=$(jq -n --arg name "$SP_NAME" --arg from "$FROM_ADDR" --arg host "$SMTP_HOST" '{
  name:$name, interface_type:"SMTP", from_address:$from, host:$host,
  username:"", password:"", ignore_cert_errors:true, headers:[]
}')
create smtp "$sp_payload" "Sending Profile '$SP_NAME'" >/dev/null

# 2) Landing Page (captures submitted creds; redirects onward)
lp_payload=$(jq -n --arg name "$LP_NAME" --rawfile html "$LANDING_HTML" '{
  name:$name, html:$html, capture_credentials:true, capture_passwords:true,
  redirect_url:"https://example.com"
}')
create pages "$lp_payload" "Landing Page '$LP_NAME'" >/dev/null

# 3) Email Template (the AI lure; {{.URL}} is the tracked link)
tpl_payload=$(jq -n --arg name "$TPL_NAME" --arg subj "$SUBJECT" --rawfile html "$EMAIL_HTML" '{
  name:$name, subject:$subj, html:$html, text:"", attachments:[]
}')
create templates "$tpl_payload" "Email Template '$TPL_NAME'" >/dev/null

# 4) Group (one fictional target)
grp_payload=$(jq -n --arg name "$GRP_NAME" --arg fn "$T_FIRST" --arg ln "$T_LAST" \
  --arg em "$T_EMAIL" --arg pos "$T_POS" '{
  name:$name, targets:[{first_name:$fn, last_name:$ln, email:$em, position:$pos}]
}')
create groups "$grp_payload" "Group '$GRP_NAME'" >/dev/null

# 5) Campaign - references the above BY NAME, launches now.
launch_date=$(date -u +%Y-%m-%dT%H:%M:%SZ)
camp_payload=$(jq -n --arg name "$CAMPAIGN_NAME" --arg url "$PHISH_URL" --arg ld "$launch_date" \
  --arg sp "$SP_NAME" --arg lp "$LP_NAME" --arg tpl "$TPL_NAME" --arg grp "$GRP_NAME" '{
  name:$name, url:$url, launch_date:$ld,
  page:{name:$lp}, template:{name:$tpl}, smtp:{name:$sp}, groups:[{name:$grp}]
}')
log "Launching campaign '$CAMPAIGN_NAME'"
camp_id=$(create campaigns "$camp_payload" "Campaign '$CAMPAIGN_NAME'")
ok "campaign launched - email should now be in Mailpit (http://localhost:8025)"

# ---------- Optionally simulate the victim ----------
if [[ "$SIMULATE" -eq 1 ]]; then
  log "Simulating the victim (click + credential submit)"
  # The per-recipient RId is the result id; it IS the ?rid= token in the tracked URL.
  rid=$(api GET "/api/campaigns/$camp_id" | jq -r '.results[0].id // empty')
  [[ -n "$rid" ]] || die "could not read recipient rid from campaign results"
  click_url="$PHISH_URL/?rid=$rid"

  # Click: GET the landing page (advances timeline to 'Clicked Link').
  curl -s "$click_url" -o /dev/null && ok "clicked: $click_url"
  # Submit: POST the form fields the landing page uses (username/password) -> 'Submitted Data'.
  curl -s -X POST "$click_url" \
       --data-urlencode "username=$T_EMAIL" \
       --data-urlencode "password=$FAKE_PASSWORD" -o /dev/null \
    && ok "submitted fake credentials ($T_EMAIL / $FAKE_PASSWORD)"
  sleep 1   # let GoPhish record the events
else
  warn "skipping victim simulation (--no-simulate). Open the mail in Mailpit and click to advance the timeline."
fi

# ---------- Summary ----------
log "Campaign summary"
api GET "/api/campaigns/$camp_id/summary" \
  | jq '{name, status, stats}' 2>/dev/null \
  || api GET "/api/campaigns/$camp_id/summary"

cat <<EOF

Next:
  - Dashboard : $ADMIN_URL  (Campaigns -> $CAMPAIGN_NAME)
  - Inbox     : http://localhost:8025   (the delivered lure)
  - IOCs live : docker compose logs -f phish-proxy   (watch the rid= / /track / /report hits)
  - Reset     : ./run-campaign.sh --clean
EOF
