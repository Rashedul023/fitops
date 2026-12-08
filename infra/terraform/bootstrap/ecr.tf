# One private image repository per image (TSD 6.2). Images survive a PROD rebuild.
locals {
  images = [
    "member-service", "membership-service", "class-service", "notification-service", "frontend",
    "exporter", "backup", "generator",
  ]
}

resource "aws_ecr_repository" "this" {
  for_each             = toset(local.images)
  name                 = "${local.prefix}-ecr-${each.key}"
  image_tag_mutability = "IMMUTABLE" # a tag can never be moved to another image
  force_delete         = true        # allows terraform destroy at handover (deletes the images)

  image_scanning_configuration {
    scan_on_push = true # AWS checks each pushed image for known vulnerabilities
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = {
    Name = "${local.prefix}-ecr-${each.key}"
  }
}

# Keep storage small: only the newest 10 images of each repository
resource "aws_ecr_lifecycle_policy" "this" {
  for_each   = aws_ecr_repository.this
  repository = each.value.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the last 10 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}
