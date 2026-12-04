#!/usr/bin/env bash
# test-alerts.sh — prove the monitoring + notification path end to end.
# Run AFTER terraform apply, from a shell with AWS credentials
# (AWS_PROFILE=depi-team-n). It does NOT change any resource: it sends
# one test mail and forces each alarm to ALARM for a moment, so the
# admin gets the mails and the dashboard (http://localhost:8090) turns
# red. Metric-based alarms flip back to OK on their own at the next
# evaluation, so there is nothing to reset.
# Usage: AWS_PROFILE=depi-team-n bash scripts/test-alerts.sh
set -uo pipefail
REGION="${AWS_REGION:-us-east-1}"
PREFIX="${ALARM_PREFIX:-cloud-guardian-depi-2026-dev}"
TOPIC_ARN="$(aws sns list-topics --region "$REGION" \
  --query "Topics[?ends_with(TopicArn, ':$PREFIX-alerts')].TopicArn" \
  --output text)"
[ -n "$TOPIC_ARN" ] || { echo "SNS topic $PREFIX-alerts not found. Did you apply?"; exit 1; }
echo "Topic: $TOPIC_ARN"
echo "== 1. SNS test mail =="
aws sns publish --region "$REGION" --topic-arn "$TOPIC_ARN" \
  --subject "Cloud Guardian test alert" \
  --message "Test notification from scripts/test-alerts.sh. If you got this mail, SNS alerts work."
echo "Check the admin inbox now, then open the dashboard: http://localhost:8090"
echo "== 2. Force each alarm to ALARM =="
for a in lambda-errors alb-5xx backup-failed; do
  aws cloudwatch set-alarm-state --region "$REGION" \
    --alarm-name "$PREFIX-$a" --state-value ALARM \
    --state-reason "test-alerts.sh: proving the notification path"
  echo "forced $a -> ALARM (mail on its way, dashboard turns red)"
done
echo "== Done. Check: admin inbox (4 mails) + dashboard Monitoring view. =="
echo "The alarms flip back to OK on their own at the next evaluation."
