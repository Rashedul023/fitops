# External availability probe (#660679, DR-13): someone checks the site from outside.
# A small Lambda runs every 5 min in service hours (Mon-Fri 08:00-19:25 Dhaka), finds the PROD
# server by its tags (the public IP changes daily), calls the site and the API, writes
# FitOps/Probe metrics. One alarm sends an e-mail through the SNS topic when the site is down
# for 10 min. Outside service hours there is no data, and the alarm stays quiet.


variable "probe_enabled" {
  description = "false pauses the probe schedule (the Lambda and the alarm stay)"
  type        = bool
  default     = true
}

variable "probe_cron" {
  description = "When the probe runs (EventBridge cron, Dhaka time). The Lambda skips runs after 19:25."
  type        = string
  default     = "cron(0/5 8-19 ? * MON-FRI *)"
}

locals {
  probe_name = "${local.prefix}-lambda-probe"
}

data "archive_file" "probe" {
  type        = "zip"
  source_file = "${path.module}/lambda/probe.py"
  output_path = "${path.module}/.build/probe.zip" # .build/ is git-ignored
}

# ---------------------------------------------------------------- role of the Lambda

data "aws_iam_policy_document" "lambda_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "probe" {
  name                 = "${local.prefix}-role-probe"
  description          = "External probe Lambda: find the PROD server, write FitOps/Probe metrics and its own logs"
  assume_role_policy   = data.aws_iam_policy_document.lambda_trust.json
  permissions_boundary = local.permissions_boundary_arn

  tags = { Name = "${local.prefix}-role-probe" }
}

data "aws_iam_policy_document" "probe" {
  statement {
    sid       = "FindServer"
    actions   = ["ec2:DescribeInstances"] # cannot be limited by resource; read only
    resources = ["*"]
  }
  statement {
    sid       = "WriteProbeMetrics"
    actions   = ["cloudwatch:PutMetricData"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "cloudwatch:namespace"
      values   = ["FitOps/Probe"]
    }
  }
  statement {
    sid       = "OwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.probe.arn}:*"]
  }
}

resource "aws_iam_role_policy" "probe" {
  name   = "${local.prefix}-policy-probe"
  role   = aws_iam_role.probe.id
  policy = data.aws_iam_policy_document.probe.json
}

# ---------------------------------------------------------------- the Lambda and its logs

# Lambda writes to /aws/lambda/<function name> (AWS fixed path); created here to keep it 7 days
resource "aws_cloudwatch_log_group" "probe" {
  name              = "/aws/lambda/${local.probe_name}"
  retention_in_days = 7

  tags = { Name = "/aws/lambda/${local.probe_name}" }
}

resource "aws_lambda_function" "probe" {
  function_name    = local.probe_name
  description      = "FitOps external availability probe (site + API) every 5 min in service hours"
  role             = aws_iam_role.probe.arn
  runtime          = "python3.13"
  handler          = "probe.handler"
  filename         = data.archive_file.probe.output_path
  source_code_hash = data.archive_file.probe.output_base64sha256
  timeout          = 30
  memory_size      = 128
  architectures    = ["arm64"] # cheapest

  environment {
    variables = {
      INSTANCE_NAME = "${local.prefix}-ec2-app-01"
      OWNER         = local.owner
      NAMESPACE     = "FitOps/Probe"
      API_PATH      = "/api/classes/sessions"
      SERVICE_END   = "19:25"
    }
  }

  tags = { Name = local.probe_name }

  depends_on = [aws_cloudwatch_log_group.probe, aws_iam_role_policy.probe]
}

# ---------------------------------------------------------------- schedule (same group as stop/start)

resource "aws_iam_role" "probe_scheduler" {
  name                 = "${local.prefix}-role-probe-scheduler"
  description          = "EventBridge Scheduler calls the probe Lambda"
  assume_role_policy   = data.aws_iam_policy_document.scheduler_trust.json # from iam.tf
  permissions_boundary = local.permissions_boundary_arn

  tags = { Name = "${local.prefix}-role-probe-scheduler" }
}

resource "aws_iam_role_policy" "probe_scheduler" {
  name = "${local.prefix}-policy-probe-scheduler"
  role = aws_iam_role.probe_scheduler.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "InvokeProbe"
      Effect   = "Allow"
      Action   = "lambda:InvokeFunction"
      Resource = aws_lambda_function.probe.arn
    }]
  })
}

resource "aws_scheduler_schedule" "probe" {
  name        = "${local.prefix}-schedule-probe"
  group_name  = aws_scheduler_schedule_group.main.name
  description = "External probe every 5 min, Mon-Fri 08:00-19:25 Dhaka (off on holidays)"
  state       = var.probe_enabled && !var.holiday ? "ENABLED" : "DISABLED"

  schedule_expression          = var.probe_cron
  schedule_expression_timezone = "Asia/Dhaka"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_lambda_function.probe.arn
    role_arn = aws_iam_role.probe_scheduler.arn

    retry_policy {
      maximum_retry_attempts       = 0 # the next run is 5 min later anyway
      maximum_event_age_in_seconds = 300
    }
  }
}

# ---------------------------------------------------------------- alarm -> SNS e-mail

resource "aws_cloudwatch_metric_alarm" "probe" {
  alarm_name          = "${local.prefix}-alarm-probe"
  alarm_description   = "FitOps site or API not answering from outside for 10 min (2 probe runs in a row)"
  namespace           = "FitOps/Probe"
  metric_name         = "Up"
  dimensions          = { Check = "all" }
  statistic           = "Minimum"
  period              = 300
  evaluation_periods  = 2
  datapoints_to_alarm = 2
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "notBreaching" # no runs at night / weekends
  alarm_actions       = [data.aws_sns_topic.alerts.arn]
  ok_actions          = [data.aws_sns_topic.alerts.arn]

  tags = { Name = "${local.prefix}-alarm-probe" }
}

output "probe" {
  description = "External probe: Lambda, schedule and alarm"
  value = {
    lambda   = aws_lambda_function.probe.function_name
    schedule = "${aws_scheduler_schedule.probe.schedule_expression} ${aws_scheduler_schedule.probe.state}"
    alarm    = aws_cloudwatch_metric_alarm.probe.alarm_name
  }
}
