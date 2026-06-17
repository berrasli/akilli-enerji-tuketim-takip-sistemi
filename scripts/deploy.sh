#!/usr/bin/env bash
set -e
export AWS_PAGER=""
aws_file_uri() { local P; P=$(cygpath -m "$1" 2>/dev/null || echo "$1"); echo "file://$P"; }
aws_fileb_uri() { local P; P=$(cygpath -m "$1" 2>/dev/null || echo "$1"); echo "fileb://$P"; }

PROJECT="smart-energy-iot"
REGION="${AWS_REGION:-eu-central-1}"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
TABLE_NAME="EnergyReadings"
LAMBDA_NAME="smart-energy-iot-lambda"
ROLE_NAME="smart-energy-iot-lambda-role"
API_NAME="smart-energy-iot-api"
BUCKET="smart-energy-iot-site-${ACCOUNT_ID}-${REGION}"
RULE_NAME="SmartEnergyIoTRule"
THING_NAME="energy-device-01"
POLICY_NAME="SmartEnergyDevicePolicy"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
CERT_DIR="$ROOT_DIR/certs"

mkdir -p "$BUILD_DIR" "$CERT_DIR"

echo "1) DynamoDB tablo kontrolü"
if ! aws dynamodb describe-table --table-name "$TABLE_NAME" --region "$REGION" >/dev/null 2>&1; then
  aws dynamodb create-table \
    --table-name "$TABLE_NAME" \
    --attribute-definitions AttributeName=device_id,AttributeType=S AttributeName=timestamp,AttributeType=S \
    --key-schema AttributeName=device_id,KeyType=HASH AttributeName=timestamp,KeyType=RANGE \
    --billing-mode PAY_PER_REQUEST \
    --region "$REGION"
  aws dynamodb wait table-exists --table-name "$TABLE_NAME" --region "$REGION"
fi

echo "2) IAM rol kontrolü"
cat > "$BUILD_DIR/trust-policy.json" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {"Service": "lambda.amazonaws.com"},
    "Action": "sts:AssumeRole"
  }]
}
EOF

if ! aws iam get-role --role-name "$ROLE_NAME" >/dev/null 2>&1; then
  aws iam create-role --role-name "$ROLE_NAME" --assume-role-policy-document "$(aws_file_uri "$BUILD_DIR/trust-policy.json")"
  aws iam attach-role-policy --role-name "$ROLE_NAME" --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
fi

cat > "$BUILD_DIR/lambda-dynamodb-policy.json" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Action": ["dynamodb:PutItem", "dynamodb:Scan", "dynamodb:Query"],
    "Resource": "arn:aws:dynamodb:${REGION}:${ACCOUNT_ID}:table/${TABLE_NAME}"
  }]
}
EOF
aws iam put-role-policy --role-name "$ROLE_NAME" --policy-name SmartEnergyDynamoDBAccess --policy-document "$(aws_file_uri "$BUILD_DIR/lambda-dynamodb-policy.json")"
ROLE_ARN=$(aws iam get-role --role-name "$ROLE_NAME" --query Role.Arn --output text)
sleep 10

echo "3) Lambda paketleme"
python - <<'PYZIP'
import zipfile
from pathlib import Path

build = Path("build/lambda.zip")
build.parent.mkdir(exist_ok=True)

with zipfile.ZipFile(build, "w", zipfile.ZIP_DEFLATED) as z:
    z.write("backend/lambda_function.py", "lambda_function.py")
PYZIP

if ! aws lambda get-function --function-name "$LAMBDA_NAME" --region "$REGION" >/dev/null 2>&1; then
  aws lambda create-function \
    --function-name "$LAMBDA_NAME" \
    --runtime python3.12 \
    --handler lambda_function.lambda_handler \
    --zip-file "$(aws_fileb_uri "$BUILD_DIR/lambda.zip")" \
    --role "$ROLE_ARN" \
    --environment "Variables={TABLE_NAME=$TABLE_NAME}" \
    --timeout 15 \
    --region "$REGION"
else
  aws lambda update-function-code --function-name "$LAMBDA_NAME" --zip-file "$(aws_fileb_uri "$BUILD_DIR/lambda.zip")" --region "$REGION"
  aws lambda update-function-configuration --function-name "$LAMBDA_NAME" --environment "Variables={TABLE_NAME=$TABLE_NAME}" --region "$REGION" >/dev/null
fi
LAMBDA_ARN=$(aws lambda get-function --function-name "$LAMBDA_NAME" --region "$REGION" --query Configuration.FunctionArn --output text)

echo "4) API Gateway oluşturma"
API_ID=$(aws apigatewayv2 get-apis --region "$REGION" --query "Items[?Name=='$API_NAME'].ApiId | [0]" --output text)
if [ "$API_ID" = "None" ] || [ -z "$API_ID" ]; then
  API_ID=$(aws apigatewayv2 create-api --name "$API_NAME" --protocol-type HTTP --region "$REGION" --query ApiId --output text)
fi

INTEGRATION_ID=$(aws apigatewayv2 get-integrations --api-id "$API_ID" --region "$REGION" --query "Items[0].IntegrationId" --output text 2>/dev/null || true)
if [ "$INTEGRATION_ID" = "None" ] || [ -z "$INTEGRATION_ID" ]; then
  INTEGRATION_ID=$(aws apigatewayv2 create-integration \
    --api-id "$API_ID" \
    --integration-type AWS_PROXY \
    --integration-uri "$LAMBDA_ARN" \
    --payload-format-version "2.0" \
    --region "$REGION" \
    --query IntegrationId --output text)
fi

aws apigatewayv2 create-route --api-id "$API_ID" --route-key "GET /readings" --target "integrations/$INTEGRATION_ID" --region "$REGION" >/dev/null 2>&1 || true
aws apigatewayv2 create-route --api-id "$API_ID" --route-key "GET /stats" --target "integrations/$INTEGRATION_ID" --region "$REGION" >/dev/null 2>&1 || true
aws apigatewayv2 create-stage --api-id "$API_ID" --stage-name '$default' --auto-deploy --region "$REGION" >/dev/null 2>&1 || true
aws lambda add-permission --function-name "$LAMBDA_NAME" --statement-id api-gateway-invoke --action lambda:InvokeFunction --principal apigateway.amazonaws.com --source-arn "arn:aws:execute-api:${REGION}:${ACCOUNT_ID}:${API_ID}/*/*/*" --region "$REGION" >/dev/null 2>&1 || true
API_URL="https://${API_ID}.execute-api.${REGION}.amazonaws.com"

echo "5) IoT Core topic rule oluşturma"
aws lambda add-permission --function-name "$LAMBDA_NAME" --statement-id iot-core-invoke --action lambda:InvokeFunction --principal iot.amazonaws.com --source-arn "arn:aws:iot:${REGION}:${ACCOUNT_ID}:rule/${RULE_NAME}" --region "$REGION" >/dev/null 2>&1 || true
cat > "$BUILD_DIR/iot-rule.json" <<EOF
{
  "sql": "SELECT *, topic(2) as device_id FROM 'energy/+/telemetry'",
  "awsIotSqlVersion": "2016-03-23",
  "ruleDisabled": false,
  "actions": [{"lambda": {"functionArn": "${LAMBDA_ARN}"}}]
}
EOF
aws iot create-topic-rule --rule-name "$RULE_NAME" --topic-rule-payload "$(aws_file_uri "$BUILD_DIR/iot-rule.json")" --region "$REGION" >/dev/null 2>&1 || true

echo "6) IoT Thing, sertifika ve policy oluşturma"
aws iot create-thing --thing-name "$THING_NAME" --region "$REGION" >/dev/null 2>&1 || true
if [ ! -f "$CERT_DIR/certificateArn.txt" ]; then
  CERT_ARN=$(aws iot create-keys-and-certificate \
    --set-as-active \
    --certificate-pem-outfile "$CERT_DIR/device.pem.crt" \
    --public-key-outfile "$CERT_DIR/public.pem.key" \
    --private-key-outfile "$CERT_DIR/private.pem.key" \
    --region "$REGION" \
    --query certificateArn --output text)
  echo "$CERT_ARN" > "$CERT_DIR/certificateArn.txt"
else
  CERT_ARN=$(cat "$CERT_DIR/certificateArn.txt")
fi

cat > "$BUILD_DIR/iot-policy.json" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["iot:Connect"],
      "Resource": "arn:aws:iot:${REGION}:${ACCOUNT_ID}:client/${THING_NAME}"
    },
    {
      "Effect": "Allow",
      "Action": ["iot:Publish"],
      "Resource": "arn:aws:iot:${REGION}:${ACCOUNT_ID}:topic/energy/${THING_NAME}/telemetry"
    }
  ]
}
EOF
aws iot create-policy --policy-name "$POLICY_NAME" --policy-document "$(aws_file_uri "$BUILD_DIR/iot-policy.json")" --region "$REGION" >/dev/null 2>&1 || true
aws iot attach-policy --policy-name "$POLICY_NAME" --target "$CERT_ARN" --region "$REGION" >/dev/null 2>&1 || true
aws iot attach-thing-principal --thing-name "$THING_NAME" --principal "$CERT_ARN" --region "$REGION" >/dev/null 2>&1 || true
curl -s https://www.amazontrust.com/repository/AmazonRootCA1.pem -o "$CERT_DIR/AmazonRootCA1.pem"
IOT_ENDPOINT=$(aws iot describe-endpoint --endpoint-type iot:Data-ATS --region "$REGION" --query endpointAddress --output text)

echo "7) S3 statik site yayınlama"
if ! aws s3api head-bucket --bucket "$BUCKET" >/dev/null 2>&1; then
  if [ "$REGION" = "us-east-1" ]; then
    aws s3api create-bucket --bucket "$BUCKET" --region "$REGION"
  else
    aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" --create-bucket-configuration LocationConstraint="$REGION"
  fi
fi
aws s3api put-bucket-website --bucket "$BUCKET" --website-configuration '{"IndexDocument":{"Suffix":"index.html"},"ErrorDocument":{"Key":"index.html"}}'
aws s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration BlockPublicAcls=false,IgnorePublicAcls=false,BlockPublicPolicy=false,RestrictPublicBuckets=false
cat > "$BUILD_DIR/bucket-policy.json" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": "*",
    "Action": "s3:GetObject",
    "Resource": "arn:aws:s3:::${BUCKET}/*"
  }]
}
EOF
aws s3api put-bucket-policy --bucket "$BUCKET" --policy "$(aws_file_uri "$BUILD_DIR/bucket-policy.json")"
cp "$ROOT_DIR/frontend/config.js" "$BUILD_DIR/config.js"
sed -i.bak "s|https://API_ID.execute-api.REGION.amazonaws.com|${API_URL}|g" "$BUILD_DIR/config.js"
aws s3 cp "$ROOT_DIR/frontend" "s3://${BUCKET}" --recursive --exclude "config.js"
aws s3 cp "$BUILD_DIR/config.js" "s3://${BUCKET}/config.js"

SITE_URL="http://${BUCKET}.s3-website.${REGION}.amazonaws.com"
cat > "$ROOT_DIR/DEPLOY_OUTPUT.txt" <<EOF
SITE_URL=${SITE_URL}
API_URL=${API_URL}
IOT_ENDPOINT=${IOT_ENDPOINT}
THING_NAME=${THING_NAME}
CERTIFICATE=$CERT_DIR/device.pem.crt
PRIVATE_KEY=$CERT_DIR/private.pem.key
ROOT_CA=$CERT_DIR/AmazonRootCA1.pem
EOF

echo ""
echo "Kurulum tamamlandı. Bilgiler DEPLOY_OUTPUT.txt dosyasına yazıldı."
echo "Site: $SITE_URL"
echo "API: $API_URL"
echo "IoT Endpoint: $IOT_ENDPOINT"
