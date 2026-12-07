#!/usr/bin/env bash
# Creates the emitter: a Lambda function that runs once a minute and logs 60 JSON requests. Run once: ./setup.sh
set -u
if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ]; then echo "Run this without sudo: ./setup.sh (with sudo, the files it creates belong to root)." >&2; exit 1; fi
cd "$(dirname "$0")"
L=aws-cloudwatch-beanie
H=$(bash .lab/handle.sh) || exit 1
F=beanie-emitter-$H
P=/beanie-lab/$H/error-rate
echo "Your handle: $H (classmates share this account; every name and tag carries it)"
aws sts get-caller-identity >/dev/null 2>&1 || { echo "No working AWS credentials." >&2; exit 1; }
ACCT=$(aws sts get-caller-identity --query Account --output text)
REGION=$(aws configure get region); REGION=${AWS_REGION:-${AWS_DEFAULT_REGION:-${REGION:-us-east-1}}}
if aws lambda get-function --function-name $F >/dev/null 2>&1; then echo "Your emitter already exists."; exit 0; fi
python3 - <<'PY'
import zipfile
with zipfile.ZipFile("emitter.zip", "w", zipfile.ZIP_DEFLATED) as z:
    z.write("emitter/handler.py", "handler.py")
PY
aws ssm put-parameter --name $P --type String --value 0 --overwrite --tags Key=lab,Value=$L Key=student,Value=$H >/dev/null 2>&1 || aws ssm put-parameter --name $P --type String --value 0 --overwrite >/dev/null
aws ssm add-tags-to-resource --resource-type Parameter --resource-id $P --tags Key=lab,Value=$L Key=student,Value=$H >/dev/null 2>&1
aws iam create-role --role-name $F-role --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"lambda.amazonaws.com"},"Action":"sts:AssumeRole"}]}' --tags Key=lab,Value=$L Key=student,Value=$H >/dev/null
aws iam attach-role-policy --role-name $F-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
aws iam put-role-policy --role-name $F-role --policy-name read-error-rate --policy-document "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"ssm:GetParameter\",\"Resource\":\"arn:aws:ssm:$REGION:$ACCT:parameter$P\"}]}"
sleep 12
aws lambda create-function --function-name $F --runtime python3.12 --handler handler.lambda_handler --role arn:aws:iam::$ACCT:role/$F-role \
  --zip-file fileb://emitter.zip --timeout 20 --memory-size 128 --environment "Variables={ERROR_RATE_PARAM=$P}" --tags lab=$L,student=$H >/dev/null || { echo "could not create the function (the role may need a few more seconds: run ./setup.sh again)"; exit 1; }
aws lambda wait function-active --function-name $F
aws events put-rule --name $F-every-minute --schedule-expression 'rate(1 minute)' --tags Key=lab,Value=$L Key=student,Value=$H >/dev/null
aws lambda add-permission --function-name $F --statement-id events --action lambda:InvokeFunction --principal events.amazonaws.com --source-arn arn:aws:events:$REGION:$ACCT:rule/$F-every-minute >/dev/null
aws events put-targets --rule $F-every-minute --targets "Id=1,Arn=arn:aws:lambda:$REGION:$ACCT:function:$F" >/dev/null
rm -f emitter.zip
cat <<TXT
The emitter is running: every minute it writes 60 JSON request lines to the log group /aws/lambda/$F.
  Error rate right now: 0%   (change it with:  aws ssm put-parameter --name $P --type String --value 30 --overwrite)
The first log lines appear within two minutes. Region: $REGION.
TXT
