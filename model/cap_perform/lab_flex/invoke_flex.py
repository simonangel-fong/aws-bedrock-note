import json
import time

import boto3
from botocore.exceptions import ClientError

client = boto3.client("bedrock-runtime", region_name="us-east-1")

MODEL_ID = "amazon.nova-lite-v1:0"

payload = {
    # On-Demand Flex: lowest cost, best-effort availability
    "service_tier": "flex",
    "messages": [
        {
            "role": "user",
            "content": [{"text": "Explain what a webhook is in three short bullet points."}],
        }
    ],
    "inferenceConfig": {
        "maxTokens": 300,
        "temperature": 0.3,
    },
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
        )
        elapsed = time.time() - start

        body = json.loads(response["body"].read().decode("utf-8"))
        print(body["output"]["message"]["content"][0]["text"])
        print(f"\nlatency: {elapsed:.2f}s")
        print(f"usage: {body.get('usage')}")
        break
    except ClientError as e:
        code = e.response["Error"]["Code"]
        if code in ("ThrottlingException", "ServiceUnavailableException"):
            wait = 2**attempt
            print(f"{code}, retry in {wait}s")
            time.sleep(wait)
        else:
            raise
