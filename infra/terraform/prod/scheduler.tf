# Evening stop and morning start of the PROD server (#660656, MH-9: PROD only costs money in working hours).
# EventBridge Scheduler calls EC2 directly (universal target), with the scheduler role from iam.tf,
# which may only start/stop instances tagged Owner = trainee-30251.
# Times are Dhaka time. The schedules live in this stack, so a rebuild points them at the new server.

variable "schedules_enabled" {
  description = "false pauses both schedules (e.g. while working late)"
  type        = bool
  default     = true
}

variable "holiday" {
  description = "true skips the morning start (set the evening before a holiday, back to false after)"
  type        = bool
  default     = false
}

variable "stop_cron" {
  description = "When the server stops (EventBridge cron, Dhaka time): 19:30 every day, 30 min after the office day ends"
  type        = string
  default     = "cron(30 19 * * ? *)"
}

variable "start_cron" {
  description = "When the server starts (EventBridge cron, Dhaka time): 07:45 Monday to Friday, so FitOps is ready by 08:00"
  type        = string
  default     = "cron(45 7 ? * MON-FRI *)"
}

resource "aws_scheduler_schedule_group" "main" {
  name = "${local.prefix}-schedules" # own group; the academy policy allows only trainee-30251-* names

  tags = {
    Name = "${local.prefix}-schedules"
  }
}

resource "aws_scheduler_schedule" "stop" {
  name        = "${local.prefix}-schedule-stop"
  group_name  = aws_scheduler_schedule_group.main.name
  description = "Stop the PROD server in the evening"
  state       = var.schedules_enabled ? "ENABLED" : "DISABLED"

  schedule_expression          = var.stop_cron
  schedule_expression_timezone = "Asia/Dhaka"

  flexible_time_window {
    mode = "OFF" # exactly on time
  }

  target {
    arn      = "arn:aws:scheduler:::aws-sdk:ec2:stopInstances" # call the EC2 API directly, no Lambda
    role_arn = aws_iam_role.scheduler.arn
    input    = jsonencode({ InstanceIds = [aws_instance.app.id] })

    retry_policy {
      maximum_retry_attempts       = 3
      maximum_event_age_in_seconds = 3600
    }
  }
}

resource "aws_scheduler_schedule" "start" {
  name        = "${local.prefix}-schedule-start"
  group_name  = aws_scheduler_schedule_group.main.name
  description = "Start the PROD server on working mornings (holiday switch: var.holiday)"
  state       = var.schedules_enabled && !var.holiday ? "ENABLED" : "DISABLED"

  schedule_expression          = var.start_cron
  schedule_expression_timezone = "Asia/Dhaka"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = "arn:aws:scheduler:::aws-sdk:ec2:startInstances"
    role_arn = aws_iam_role.scheduler.arn
    input    = jsonencode({ InstanceIds = [aws_instance.app.id] })

    retry_policy {
      maximum_retry_attempts       = 3
      maximum_event_age_in_seconds = 3600
    }
  }
}

output "schedules" {
  description = "Stop/start schedules and whether they are on"
  value = {
    group = aws_scheduler_schedule_group.main.name
    stop  = "${aws_scheduler_schedule.stop.schedule_expression} ${aws_scheduler_schedule.stop.state}"
    start = "${aws_scheduler_schedule.start.schedule_expression} ${aws_scheduler_schedule.start.state}"
  }
}
