output "vpc_id" {
  description = "VPC of FitOps PROD"
  value       = aws_vpc.main.id
}

output "public_subnet_id" {
  description = "The one public subnet"
  value       = aws_subnet.public_a.id
}

output "security_group_id" {
  description = "Security group of the PROD server (port 80 in)"
  value       = aws_security_group.app.id
}

output "node_role_arn" {
  description = "Role of the PROD server"
  value       = aws_iam_role.node.arn
}

output "node_instance_profile" {
  description = "Instance profile used by the EC2 (Day 8)"
  value       = aws_iam_instance_profile.node.name
}

output "scheduler_role_arn" {
  description = "Role used by the start/stop schedules (Day 9)"
  value       = aws_iam_role.scheduler.arn
}


output "instance_id" {
  description = "The PROD server"
  value       = aws_instance.app.id
}

output "prod_url" {
  description = "PROD URL right after apply; the IP changes at every start, use scripts/prod-url.sh later"
  value       = "http://${aws_instance.app.public_ip}"
}
