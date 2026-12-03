#!/usr/bin/env bash
# PocketShip: deploy a static site to AWS Amplify Hosting from AWS CloudShell
# (or any shell with AWS CLI v2). No laptop, no local setup, no Git integration needed.
#
# Usage:  bash deploy.sh [app-name] [site-dir] [branch]
# Re-running it redeploys the same app, so it is safe to run again after every change.
set -euo pipefail

APP_NAME="${1:-pocketship}"
SITE_DIR="${2:-site}"
BRANCH="${3:-main}"
REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-us-east-1}}"
export AWS_DEFAULT_REGION="$REGION"

if [ ! -f "$SITE_DIR/index.html" ]; then
  echo "ERROR: $SITE_DIR/index.html not found. Point the second argument at the folder that holds index.html."
  exit 1
fi

echo "[1/5] Amplify app '$APP_NAME' in $REGION"
APP_ID=$(aws amplify list-apps --max-results 100 \
  --query "apps[?name=='$APP_NAME'].appId" --output text | tr '\t' '\n' | grep -v '^None$' | head -n 1 || true)
if [ -z "$APP_ID" ]; then
  APP_ID=$(aws amplify create-app --name "$APP_NAME" --platform WEB \
    --description "Shipped with PocketShip" --query app.appId --output text)
  echo "      created $APP_ID"
else
  echo "      reusing $APP_ID"
fi

echo "[2/5] Branch '$BRANCH'"
if ! aws amplify get-branch --app-id "$APP_ID" --branch-name "$BRANCH" >/dev/null 2>&1; then
  aws amplify create-branch --app-id "$APP_ID" --branch-name "$BRANCH" --stage PRODUCTION >/dev/null
fi

# A deployment that was created but never started blocks the next one. Clear it.
for J in $(aws amplify list-jobs --app-id "$APP_ID" --branch-name "$BRANCH" --max-results 10 \
  --query "jobSummaries[?status=='PENDING'].jobId" --output text 2>/dev/null || true); do
  [ "$J" = "None" ] || aws amplify stop-job --app-id "$APP_ID" --branch-name "$BRANCH" --job-id "$J" >/dev/null 2>&1 || true
done

echo "[3/5] Creating deployment"
read -r JOB_ID UPLOAD_URL < <(aws amplify create-deployment --app-id "$APP_ID" --branch-name "$BRANCH" \
  --query '[jobId,zipUploadUrl]' --output text)

echo "[4/5] Packaging and uploading $SITE_DIR"
WORK=$(mktemp -d)
cp -r "$SITE_DIR"/. "$WORK"/
COMMIT=$(git -C "$SITE_DIR" rev-parse --short HEAD 2>/dev/null || echo "n/a")
cat > "$WORK/build.json" <<JSON
{"deployedAt":"$(date -u +%Y-%m-%dT%H:%M:%SZ)","commit":"$COMMIT","appId":"$APP_ID","jobId":"$JOB_ID","branch":"$BRANCH","region":"$REGION","shell":"${AWS_EXECUTION_ENV:-shell}"}
JSON
ZIP_BASE="$(mktemp -d)/site"
python3 -c "import shutil,sys; shutil.make_archive(sys.argv[2],'zip',sys.argv[1])" "$WORK" "$ZIP_BASE"
ZIP="$ZIP_BASE.zip"

CODE=$(curl -sS -o /dev/null -w '%{http_code}' -H 'Content-Type: application/zip' --upload-file "$ZIP" "$UPLOAD_URL" || true)
if [ "$CODE" != "200" ]; then
  CODE=$(curl -sS -o /dev/null -w '%{http_code}' --upload-file "$ZIP" "$UPLOAD_URL" || true)
fi
if [ "$CODE" != "200" ]; then
  echo "ERROR: upload failed (HTTP $CODE)"
  exit 1
fi

echo "[5/5] Starting deployment (job $JOB_ID)"
aws amplify start-deployment --app-id "$APP_ID" --branch-name "$BRANCH" --job-id "$JOB_ID" >/dev/null
STATUS="PENDING"
for _ in $(seq 1 80); do
  STATUS=$(aws amplify get-job --app-id "$APP_ID" --branch-name "$BRANCH" --job-id "$JOB_ID" \
    --query job.summary.status --output text)
  case "$STATUS" in
    SUCCEED) break ;;
    FAILED|CANCELLED) echo "ERROR: deployment $STATUS"; exit 1 ;;
  esac
  sleep 3
done
if [ "$STATUS" != "SUCCEED" ]; then
  echo "ERROR: deployment still $STATUS after waiting. Check the Amplify console."
  exit 1
fi

DOMAIN=$(aws amplify get-app --app-id "$APP_ID" --query app.defaultDomain --output text)
URL="https://$BRANCH.$DOMAIN"
echo "$URL" > .live-url
echo
echo "LIVE: $URL"
