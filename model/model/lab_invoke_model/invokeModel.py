import json
import boto3

client = boto3.client("bedrock-runtime", region_name="us-east-1")

payload = {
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

response = client.invoke_model(
    modelId="amazon.nova-lite-v1:0",
    contentType="application/json",
    accept="application/json",
    body=json.dumps(payload),
)

response_body = json.loads(response["body"].read().decode("utf-8"))
output_text = response_body["output"]["message"]["content"][0]["text"]
print(output_text)