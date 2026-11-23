#!/usr/bin/env bash
# Removes everything this lab created for YOU, including what you built. Run with: ./teardown.sh
set -u
cd "$(dirname "$0")"
H=$(bash .lab/handle.sh) || exit 1
aws sts get-caller-identity >/dev/null 2>&1 || { echo "No working AWS credentials." >&2; exit 1; }
echo "Your handle: $H (only resources named ...-$H are touched)"
F=beanie-emitter-$H; LG=/aws/lambda/$F
aws events remove-targets --rule $F-every-minute --ids 1 >/dev/null 2>&1; aws events delete-rule --name $F-every-minute >/dev/null 2>&1 && echo "deleted the schedule"
aws lambda delete-function --function-name $F >/dev/null 2>&1 && echo "deleted the function"
aws iam delete-role-policy --role-name $F-role --policy-name read-error-rate >/dev/null 2>&1
aws iam detach-role-policy --role-name $F-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole >/dev/null 2>&1
aws iam delete-role --role-name $F-role >/dev/null 2>&1 && echo "deleted the role"
aws ssm delete-parameter --name /beanie-lab/$H/error-rate >/dev/null 2>&1 && echo "deleted the parameter"
for f in $(aws logs describe-metric-filters --log-group-name $LG --query 'metricFilters[].filterName' --output text 2>/dev/null); do aws logs delete-metric-filter --log-group-name $LG --filter-name "$f" && echo "deleted metric filter $f"; done
aws logs delete-log-group --log-group-name $LG >/dev/null 2>&1 && echo "deleted the log group"
# alarms (metric and composite) named beanie-...-<handle>
A=$(aws cloudwatch describe-alarms --alarm-name-prefix beanie- --alarm-types MetricAlarm CompositeAlarm --query "[MetricAlarms[?ends_with(AlarmName, '-$H')].AlarmName, CompositeAlarms[?ends_with(AlarmName, '-$H')].AlarmName][]" --output text)
[ -n "$A" ] && aws cloudwatch delete-alarms --alarm-names $A && echo "deleted alarms: $A"
aws cloudwatch get-dashboard --dashboard-name beanie-$H >/dev/null 2>&1 && aws cloudwatch delete-dashboards --dashboard-names beanie-$H >/dev/null 2>&1 && echo "deleted the dashboard"
for t in $(aws sns list-topics --query "Topics[?ends_with(TopicArn, ':beanie-alerts-$H')].TopicArn" --output text); do aws sns delete-topic --topic-arn "$t" && echo "deleted the topic"; done
for q in $(aws logs describe-query-definitions --query "queryDefinitions[?starts_with(name, 'beanie-') && ends_with(name, '-$H')].queryDefinitionId" --output text); do aws logs delete-query-definition --query-definition-id "$q" >/dev/null && echo "deleted a saved query"; done
echo "Now run ./verify-teardown.sh"
