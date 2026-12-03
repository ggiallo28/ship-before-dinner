#!/usr/bin/env bash
# Creates the Piacere backend from AWS CloudShell: one DynamoDB table, one Lambda, one public function URL.
# Then writes site/config.json so the app switches from demo profiles to real participants.
# Usage: bash backend/setup.sh [name]     (safe to run again)
set -euo pipefail

NAME="${1:-piacere}"
REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-us-east-1}}"
export AWS_DEFAULT_REGION="$REGION"
HERE="$(cd "$(dirname "$0")" && pwd)"
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
ROLE="$NAME-lambda-role"

echo "[1/5] DynamoDB table '$NAME'"
if ! aws dynamodb describe-table --table-name "$NAME" >/dev/null 2>&1; then
  aws dynamodb create-table --table-name "$NAME" \
    --attribute-definitions AttributeName=pk,AttributeType=S \
    --key-schema AttributeName=pk,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST >/dev/null
  aws dynamodb wait table-exists --table-name "$NAME"
fi

echo "[2/5] IAM role '$ROLE'"
NEW_ROLE=0
if ! aws iam get-role --role-name "$ROLE" >/dev/null 2>&1; then
  aws iam create-role --role-name "$ROLE" --assume-role-policy-document \
    '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"lambda.amazonaws.com"},"Action":"sts:AssumeRole"}]}' >/dev/null
  NEW_ROLE=1
fi
aws iam attach-role-policy --role-name "$ROLE" \
  --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
aws iam put-role-policy --role-name "$ROLE" --policy-name table-access --policy-document \
  "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":[\"dynamodb:GetItem\",\"dynamodb:PutItem\",\"dynamodb:DeleteItem\",\"dynamodb:Scan\"],\"Resource\":\"arn:aws:dynamodb:$REGION:$ACCOUNT:table/$NAME\"}]}"
if [ "$NEW_ROLE" = 1 ]; then sleep 12; fi

echo "[3/5] Lambda function '$NAME'"
ZIP="$(mktemp -d)/fn.zip"
python3 -c "import zipfile,sys; z=zipfile.ZipFile(sys.argv[1],'w',zipfile.ZIP_DEFLATED); z.write(sys.argv[2],'handler.py'); z.close()" "$ZIP" "$HERE/handler.py"
if aws lambda get-function --function-name "$NAME" >/dev/null 2>&1; then
  aws lambda update-function-code --function-name "$NAME" --zip-file "fileb://$ZIP" >/dev/null
else
  for attempt in 1 2 3 4 5 6; do
    if aws lambda create-function --function-name "$NAME" --runtime python3.12 --handler handler.handler \
      --role "arn:aws:iam::$ACCOUNT:role/$ROLE" --zip-file "fileb://$ZIP" --timeout 10 --memory-size 256 \
      --environment "Variables={TABLE=$NAME}" >/dev/null 2>/tmp/piacere-create.err; then break; fi
    echo "      waiting for the role to be usable ($attempt)"; sleep 6
  done
  aws lambda get-function --function-name "$NAME" >/dev/null 2>&1 || { cat /tmp/piacere-create.err; exit 1; }
fi
aws lambda wait function-active-v2 --function-name "$NAME" 2>/dev/null || sleep 5

echo "[4/5] Public function URL"
if ! aws lambda get-function-url-config --function-name "$NAME" >/dev/null 2>&1; then
  aws lambda create-function-url-config --function-name "$NAME" --auth-type NONE \
    --cors '{"AllowOrigins":["*"],"AllowMethods":["GET","POST"],"AllowHeaders":["content-type"]}' >/dev/null
fi
aws lambda add-permission --function-name "$NAME" --statement-id url-public \
  --action lambda:InvokeFunctionUrl --principal "*" --function-url-auth-type NONE >/dev/null 2>&1 || true
aws lambda add-permission --function-name "$NAME" --statement-id url-invoke \
  --action lambda:InvokeFunction --principal "*" --invoked-via-function-url >/dev/null 2>&1 || true
URL=$(aws lambda get-function-url-config --function-name "$NAME" --query FunctionUrl --output text)

echo "[5/5] Smoke test"
sleep 3
PING=$(curl -s -m 15 "${URL}?action=ping" || true)
echo "      $URL -> $PING"
if [ "$PING" = '{"ok": true}' ]; then
  echo "{\"api\":\"$URL\"}" > "$HERE/../site/config.json"
  echo "API OK. site/config.json written: the app will use real participants."
else
  rm -f "$HERE/../site/config.json"
  echo "API NOT OK. The app stays on demo profiles. Send this output back."
  exit 1
fi
