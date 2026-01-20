provider "aws" {
  region = var.aws_region
}

locals {
  api_name         = "bearer-token-jessie-test"
  authorizer_name  = "${local.api_name}-authorizer"
  backend_name     = "${local.api_name}-handler"
  deployment_stage = var.stage_name
}

data "archive_file" "authorizer" {
  type        = "zip"
  source_dir  = "${path.module}/lambda_src/authorizer"
  output_path = "${path.module}/build/authorizer.zip"
}

data "archive_file" "backend" {
  type        = "zip"
  source_dir  = "${path.module}/lambda_src/backend"
  output_path = "${path.module}/build/backend.zip"
}

resource "aws_iam_role" "authorizer" {
  name               = "${local.authorizer_name}-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

resource "aws_iam_role" "backend" {
  name               = "${local.backend_name}-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

data "aws_iam_policy_document" "lambda_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy_attachment" "authorizer_basic" {
  role       = aws_iam_role.authorizer.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy_attachment" "backend_basic" {
  role       = aws_iam_role.backend.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_lambda_function" "authorizer" {
  function_name = local.authorizer_name
  handler       = "main.handler"
  runtime       = "python3.11"
  role          = aws_iam_role.authorizer.arn

  filename         = data.archive_file.authorizer.output_path
  source_code_hash = data.archive_file.authorizer.output_base64sha256

  environment {
    variables = {
      EXPECTED_BEARER_TOKEN = var.expected_bearer_token
    }
  }
}

resource "aws_lambda_function" "backend" {
  function_name = local.backend_name
  handler       = "main.handler"
  runtime       = "python3.11"
  role          = aws_iam_role.backend.arn

  filename         = data.archive_file.backend.output_path
  source_code_hash = data.archive_file.backend.output_base64sha256
}

resource "aws_api_gateway_rest_api" "this" {
  name = local.api_name
}

resource "aws_api_gateway_resource" "hello" {
  rest_api_id = aws_api_gateway_rest_api.this.id
  parent_id   = aws_api_gateway_rest_api.this.root_resource_id
  path_part   = "hello"
}

resource "aws_lambda_permission" "allow_authorizer_invoke" {
  statement_id  = "AllowExecutionFromAPIGatewayAuthorizer"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.authorizer.arn
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.this.execution_arn}/authorizers/*"
}

resource "aws_api_gateway_authorizer" "this" {
  name                             = local.authorizer_name
  rest_api_id                      = aws_api_gateway_rest_api.this.id
  authorizer_uri                   = "arn:aws:apigateway:${var.aws_region}:lambda:path/2015-03-31/functions/${aws_lambda_function.authorizer.arn}/invocations"
  authorizer_result_ttl_in_seconds = 60
  identity_source                  = "method.request.header.Authorization"
  type                             = "TOKEN"

  depends_on = [aws_lambda_permission.allow_authorizer_invoke]
}

resource "aws_api_gateway_method" "hello_get" {
  rest_api_id   = aws_api_gateway_rest_api.this.id
  resource_id   = aws_api_gateway_resource.hello.id
  http_method   = "GET"
  authorization = "CUSTOM"
  authorizer_id = aws_api_gateway_authorizer.this.id

  request_parameters = {
    "method.request.header.Authorization" = true
  }
}

resource "aws_lambda_permission" "allow_backend_invoke" {
  statement_id  = "AllowExecutionFromAPIGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.backend.arn
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.this.execution_arn}/*/*"
}

resource "aws_api_gateway_integration" "hello_integration" {
  rest_api_id = aws_api_gateway_rest_api.this.id
  resource_id = aws_api_gateway_resource.hello.id
  http_method = aws_api_gateway_method.hello_get.http_method

  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.backend.invoke_arn
}

resource "aws_api_gateway_deployment" "this" {
  depends_on = [
    aws_api_gateway_integration.hello_integration,
    aws_api_gateway_method.hello_get,
  ]

  rest_api_id = aws_api_gateway_rest_api.this.id

  triggers = {
    redeployment = sha1(jsonencode({
      method  = aws_api_gateway_method.hello_get.id
      int     = aws_api_gateway_integration.hello_integration.id
      auth    = aws_api_gateway_authorizer.this.id
      lambda1 = aws_lambda_function.authorizer.source_code_hash
      lambda2 = aws_lambda_function.backend.source_code_hash
    }))
  }
}

resource "aws_api_gateway_stage" "this" {
  stage_name    = local.deployment_stage
  rest_api_id   = aws_api_gateway_rest_api.this.id
  deployment_id = aws_api_gateway_deployment.this.id
}
