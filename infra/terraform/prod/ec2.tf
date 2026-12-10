# The one PROD server. It builds itself at first boot (user-data / cloud-init):
# k3s + Flux with the same installer as DEV, then Flux deploys clusters/prod from GitHub.

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical (official Ubuntu images)

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_instance" "app" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = "t3a.medium" # the only type the academy allows
  subnet_id              = aws_subnet.public_a.id
  vpc_security_group_ids = [aws_security_group.app.id]
  iam_instance_profile   = aws_iam_instance_profile.node.name

  user_data = templatefile("${path.module}/user-data.sh.tftpl", {
    region        = var.region
    account_id    = local.account_id
    param_prefix  = "/${local.owner}/${var.project}"
    versions_b64  = filebase64("${path.module}/../../../dev/versions.env")
    installer_b64 = filebase64("${path.module}/../../../scripts/install-k3s-flux.sh")
  })
  user_data_replace_on_change = true # a changed first-boot script means a new server

  # IMDSv2 only; hop limit 2 lets pods (External Secrets) use the node role
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  credit_specification {
    # unlimited: a new t3a in "standard" starts with 0 CPU credits, so first boot
    # and every rebuild were capped at ~20% CPU (80% steal). Extra cost only above baseline.
    cpu_credits = "unlimited"
  }

  root_block_device {
    volume_type           = "gp3" # the academy allows gp3 only, at most 30 GB
    volume_size           = 30
    encrypted             = true
    delete_on_termination = true
  }

  # The root disk must carry Owner at launch (academy policy "TagOnCreate" on volumes):
  # volume_tags are sent in the launch request itself.
  volume_tags = merge(local.common_tags, {
    Name = "${local.prefix}-ebs-root-01"
  })

  lifecycle {
    ignore_changes = [ami] # a newer Ubuntu release must not replace the running server
  }

  tags = {
    Name = "${local.prefix}-ec2-app-01"
  }
}
