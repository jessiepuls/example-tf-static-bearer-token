import os

EXPECTED_BEARER_TOKEN = os.environ["EXPECTED_BEARER_TOKEN"]


def _generate_policy(principal_id: str, effect: str, resource: str) -> dict:
    """Return an IAM policy document for API Gateway."""
    return {
        "principalId": principal_id,
        "policyDocument": {
            "Version": "2012-10-17",
            "Statement": [
                {
                    "Action": "execute-api:Invoke",
                    "Effect": effect,
                    "Resource": resource,
                }
            ],
        },
        "context": {
            "authorized": "true" if effect == "Allow" else "false",
        },
    }


def handler(event, _context):
    """
    Token-based (bearer) authorizer for API Gateway REST APIs.

    API Gateway sends the bearer token in the `authorizationToken` field when
    using a TOKEN-based Lambda authorizer. For invalid or missing tokens the
    authorizer must raise an `Unauthorized` error to ensure API Gateway returns
    a 401.
    """
    token_header = event.get("authorizationToken", "")

    if not token_header:
        raise Exception("Unauthorized")  # API Gateway expects a generic error

    try:
        scheme, supplied_token = token_header.split(" ", 1)
    except ValueError:
        raise Exception("Unauthorized")

    if scheme.lower() != "bearer":
        raise Exception("Unauthorized")

    if supplied_token != EXPECTED_BEARER_TOKEN:
        raise Exception("Unauthorized")

    method_arn = event.get("methodArn", "*")
    return _generate_policy("staticBearerPrincipal", "Allow", method_arn)
