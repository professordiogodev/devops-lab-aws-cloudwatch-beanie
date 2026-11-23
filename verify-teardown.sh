#!/usr/bin/env bash
# Proves the lab left nothing in AWS. Run with: ./verify-teardown.sh
set -u
H=$(bash .lab/handle.sh) || exit 1
F=beanie-emitter-$H
ACCOUNT=$(aws sts get-caller-identity --query Account --output text 2>/dev/null) || { echo "No working AWS credentials." >&2; exit 1; }
echo "Checking account $ACCOUNT, region $(aws configure get region), handle $H"
pass=0; failn=0
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then echo "PASS  $d"; pass=$((pass+1)); else echo "FAIL  $d"; failn=$((failn+1)); fi; }
empty() { local r; r=$(eval "$1" 2>/dev/null); [ -z "$r" ] || [ "$r" = None ]; }
check "no Lambda function $F" bash -c "! aws lambda get-function --function-name $F"
check "no schedule rule $F-every-minute" bash -c "! aws events describe-rule --name $F-every-minute"
check "no IAM role $F-role" bash -c "! aws iam get-role --role-name $F-role"
check "no SSM parameter /beanie-lab/$H/error-rate" bash -c "! aws ssm get-parameter --name /beanie-lab/$H/error-rate"
check "no log group /aws/lambda/$F" empty "aws logs describe-log-groups --log-group-name-prefix /aws/lambda/$F --query 'logGroups[].logGroupName' --output text"
check "no alarm named beanie-...-$H" empty "aws cloudwatch describe-alarms --alarm-name-prefix beanie- --alarm-types CompositeAlarm MetricAlarm --query \"[MetricAlarms[?ends_with(AlarmName, '-$H')].AlarmName, CompositeAlarms[?ends_with(AlarmName, '-$H')].AlarmName][]\" --output text"
check "no dashboard named beanie-$H" bash -c "! aws cloudwatch get-dashboard --dashboard-name beanie-$H"
check "no SNS topic beanie-alerts-$H" empty "aws sns list-topics --query \"Topics[?ends_with(TopicArn, ':beanie-alerts-$H')].TopicArn\" --output text"
check "no saved Logs Insights query beanie-...-$H" empty "aws logs describe-query-definitions --query \"queryDefinitions[?starts_with(name, 'beanie-') && ends_with(name, '-$H')].name\" --output text"
echo
if [ "$failn" -eq 0 ]; then echo "TEARDOWN VERIFIED ($pass/$pass) in account $ACCOUNT"; else echo "NOT CLEAN: $failn leftover(s). Remove them and run this again."; fi
exit "$failn"
