import json
from datetime import datetime, timezone


def handler(event, _context):
    return {
        "statusCode": 200,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps(
            {
                "message": "Hello!",
                "time": datetime.now(timezone.utc).isoformat(),
                "requestContext": event.get("requestContext", {}),
            }
        ),
    }
