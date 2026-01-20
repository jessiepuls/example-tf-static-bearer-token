output "invoke_url" {
  description = "Invoke URL for the protected endpoint."
  value       = "https://${aws_api_gateway_rest_api.this.id}.execute-api.${var.aws_region}.amazonaws.com/${aws_api_gateway_stage.this.stage_name}/hello"
}
