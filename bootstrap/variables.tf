variable "region" {
  type        = string
  default     = "us-east-1"
  description = "Region of the state bucket, the Lambda and SES. Must be one where SES is available."
}

variable "project_name" {
  type    = string
  default = "secure-infra"
}

variable "sender_email" {
  type        = string
  description = "Address the alert emails come from (SES sends a verification link to it)"
}

variable "recipient_email" {
  type        = string
  description = "Address that receives the alert emails (SES sends a verification link to it too)"
}
