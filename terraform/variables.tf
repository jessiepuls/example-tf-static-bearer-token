variable "aws_region" {
  description = "AWS region to deploy resources into."
  type        = string
  default     = "us-east-1"
}

variable "expected_bearer_token" {
  description = "Static bearer token. We'll cahnge this to use secrets manager."
  type        = string
  sensitive   = true
  default     = "testing-with-a-random-string"
}

variable "stage_name" {
  description = "API Gateway stage name."
  type        = string
  default     = "dev"
}
