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

variable "vpc_cidr" {
  description = "Address range of the VPC"
  type        = string
  default     = "10.23.0.0/16"
}

variable "public_subnet_cidr" {
  description = "Address range of the one public subnet (inside vpc_cidr)"
  type        = string
  default     = "10.23.1.0/24"
}

variable "http_ingress_cidrs" {
  description = "Who may open FitOps on port 80 (customers: everyone)"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}
