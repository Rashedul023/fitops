variable "trainee_id" {
  description = "My trainee ID, used in every name and the Owner tag"
  type        = string
  default     = "30251"
}

variable "project" {
  description = "Approved application name"
  type        = string
  default     = "fitops"
}

variable "region" {
  description = "The one AWS region for the whole project"
  type        = string
  default     = "ap-south-1"
}

variable "alert_emails" {
  description = "Email addresses that receive FitOps alerts (each must confirm once)"
  type        = list(string)
  default     = ["islam.rashedul@bjitacademy.com"]
}
