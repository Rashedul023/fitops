# The server watched by AWS, even when the cluster is not (#660678, DR-13).
#   - CloudWatch agent on the host (not in Kubernetes): memory, swap and disk metrics; host and
#     container logs. Installed once by scripts/install-cw-agent.sh in the SSM shell (trainees may not create SSM associations), so the first-boot script
#     (user-data) is NOT changed: a user-data change would replace the server (DR-22).
#   - Log groups kept 7 days (AWS guideline).
#   - Alarms to the SNS topic: disk, memory, and EC2 status checks with automatic recover / reboot.
# The node role already allows the agent to write these logs and metrics (iam.tf, WriteOwnLogs / AgentReads).

data "aws_sns_topic" "alerts" {
  name = "${local.prefix}-sns-alerts" # made by bootstrap/
}

locals {
  log_groups = {
    syslog     = "Host system log: k3s, containerd, kernel, SSM agent (/var/log/syslog)"
    cloud-init = "First-boot log of the server (/var/log/cloud-init-output.log)"
    containers = "FitOps containers in fitops-prod (/var/log/pods/fitops-prod_*)"
  }

  cw_agent_config = {
    agent = {
      metrics_collection_interval = 60
      run_as_user                 = "root" # reads /var/log/pods (root only)
    }
    metrics = {
      namespace         = "FitOps/Host"
      append_dimensions = { InstanceId = "$${aws:InstanceId}" } # "$$" = a literal "$" for the agent
      # also publish each metric with only the InstanceId dimension, so alarms need nothing else.
      # Kept small on purpose: every custom metric costs about $0.30 a month (prorated per hour sent).
      aggregation_dimensions = [["InstanceId"]]
      metrics_collected = {
        mem  = { measurement = ["mem_used_percent"] }
        swap = { measurement = ["swap_used_percent"] }
        disk = { measurement = ["used_percent"], resources = ["/"], drop_device = true }
      }
    }
    logs = {
      logs_collected = {
        files = {
          collect_list = [
            {
              file_path       = "/var/log/syslog"
              log_group_name  = "/${local.owner}/${var.project}/syslog"
              log_stream_name = "{instance_id}"
            },
            {
              file_path       = "/var/log/cloud-init-output.log"
              log_group_name  = "/${local.owner}/${var.project}/cloud-init"
              log_stream_name = "{instance_id}"
            },
            {
              file_path       = "/var/log/pods/fitops-prod_*/*/*.log" # real files (/var/log/containers only has links)
              log_group_name  = "/${local.owner}/${var.project}/containers"
              log_stream_name = "{instance_id}"
            },
          ]
        }
      }
    }
  }
}

# ---------------------------------------------------------------- log groups, 7 days

resource "aws_cloudwatch_log_group" "host" {
  for_each          = local.log_groups
  name              = "/${local.owner}/${var.project}/${each.key}"
  retention_in_days = 7

  tags = {
    Name = "/${local.owner}/${var.project}/${each.key}"
  }
}

# ---------------------------------------------------------------- agent config (installed by scripts/install-cw-agent.sh)

# The agent's configuration (not a secret). The node role may read /trainee-30251/fitops/*.
resource "aws_ssm_parameter" "cw_agent_config" {
  name  = "/${local.owner}/${var.project}/cloudwatch-agent-config"
  type  = "String"
  value = jsonencode(local.cw_agent_config)

  tags = {
    Name = "/${local.owner}/${var.project}/cloudwatch-agent-config"
  }
}

# ---------------------------------------------------------------- alarms -> SNS e-mail
# While the server is stopped on schedule there is no data: "notBreaching" keeps the alarms quiet.

resource "aws_cloudwatch_metric_alarm" "disk" {
  alarm_name          = "${local.prefix}-alarm-disk"
  alarm_description   = "PROD root disk above 80 % used for 10 min (Prometheus keeps 3 GB; images and logs grow)"
  namespace           = "FitOps/Host"
  metric_name         = "disk_used_percent"
  dimensions          = { InstanceId = aws_instance.app.id }
  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 2
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [data.aws_sns_topic.alerts.arn]
  ok_actions          = [data.aws_sns_topic.alerts.arn]

  tags = { Name = "${local.prefix}-alarm-disk" }
}

resource "aws_cloudwatch_metric_alarm" "memory" {
  alarm_name          = "${local.prefix}-alarm-memory"
  alarm_description   = "PROD memory above 90 % used for 15 min (the 4 GB server swaps and Kubernetes evicts pods; DR-28)"
  namespace           = "FitOps/Host"
  metric_name         = "mem_used_percent"
  dimensions          = { InstanceId = aws_instance.app.id }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 3
  threshold           = 90
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [data.aws_sns_topic.alerts.arn]
  ok_actions          = [data.aws_sns_topic.alerts.arn]

  tags = { Name = "${local.prefix}-alarm-memory" }
}

# AWS hardware / host problem: move the server to healthy hardware (same ID, IP, disk)
resource "aws_cloudwatch_metric_alarm" "status_system" {
  alarm_name          = "${local.prefix}-alarm-status-system"
  alarm_description   = "EC2 system status check failed for 2 min: automatic recover"
  namespace           = "AWS/EC2"
  metric_name         = "StatusCheckFailed_System"
  dimensions          = { InstanceId = aws_instance.app.id }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = ["arn:aws:automate:${var.region}:ec2:recover", data.aws_sns_topic.alerts.arn]
  ok_actions          = [data.aws_sns_topic.alerts.arn]

  tags = { Name = "${local.prefix}-alarm-status-system" }
}

# The server itself hangs (kernel, out of memory): reboot it
resource "aws_cloudwatch_metric_alarm" "status_instance" {
  alarm_name          = "${local.prefix}-alarm-status-instance"
  alarm_description   = "EC2 instance status check failed for 3 min: automatic reboot"
  namespace           = "AWS/EC2"
  metric_name         = "StatusCheckFailed_Instance"
  dimensions          = { InstanceId = aws_instance.app.id }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = ["arn:aws:automate:${var.region}:ec2:reboot", data.aws_sns_topic.alerts.arn]
  ok_actions          = [data.aws_sns_topic.alerts.arn]

  tags = { Name = "${local.prefix}-alarm-status-instance" }
}

output "cloudwatch" {
  description = "Log groups and alarms of the PROD server"
  value = {
    log_groups = [for g in aws_cloudwatch_log_group.host : g.name]
    alarms = [
      aws_cloudwatch_metric_alarm.disk.alarm_name,
      aws_cloudwatch_metric_alarm.memory.alarm_name,
      aws_cloudwatch_metric_alarm.status_system.alarm_name,
      aws_cloudwatch_metric_alarm.status_instance.alarm_name,
    ]
  }
}
