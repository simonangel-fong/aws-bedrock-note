import json
import time

import boto3
from botocore.exceptions import ClientError

client = boto3.client("bedrock-runtime", region_name="us-east-1")

MODEL_ID = "us.amazon.nova-pro-v1:0"

payload = {
    "messages": [
        {
            "role": "user",
            "content": [{"text": "Summarize the benefits of async processing in three bullet points."}],
        }
    ],
    "inferenceConfig": {"maxTokens": 300, "temperature": 0.5},
}

# Flex may be throttled, so retry with exponential backoff
for attempt in range(5):
    try:
        start = time.time()
        response = client.invoke_model(
            modelId=MODEL_ID,
            contentType="application/json",
            accept="application/json",
            body=json.dumps(payload),
            # On-Demand Flex: a request parameter, NOT a body field
            serviceTier="flex",
        )
        elapsed = time.time() - start

        body = json.loads(response["body"].read().decode("utf-8"))
        print(body["output"]["message"]["content"][0]["text"])
        print(f"\nlatency: {elapsed:.2f}s")
        print(f"usage: {body['usage']}")
        break
    except ClientError as e:
        code = e.response["Error"]["Code"]
        if code in ("ThrottlingException", "ServiceUnavailableException"):
            wait = 2**attempt
            print(f"{code}, retry in {wait}s")
            time.sleep(wait)
        else:
            raise
