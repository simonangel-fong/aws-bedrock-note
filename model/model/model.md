# Bedrock Model

[Back](../../README.md)

- [Bedrock Model](#bedrock-model)
  - [List Model](#list-model)
  - [Runtime APIs Families](#runtime-apis-families)
    - [Specific API](#specific-api)
  - [Endpoints](#endpoints)
  - [Regional availability](#regional-availability)
  - [Model lifecycle](#model-lifecycle)
  - [IAM policy](#iam-policy)
  - [Configuration](#configuration)
    - [inference parameters](#inference-parameters)
    - [Structured outputs](#structured-outputs)
    - [Latency-optimized inference](#latency-optimized-inference)
  - [`Invoke` API](#invoke-api)
    - [Example: CLI - `invoke-model`](#example-cli---invoke-model)
    - [Example: boto3 - `invoke_model`](#example-boto3---invoke_model)
    - [Example: boto3 - `invoke_model_with_response_stream`](#example-boto3---invoke_model_with_response_stream)
  - [`Converse` API](#converse-api)
    - [Example: boto3 - `converse`](#example-boto3---converse)

---

## List Model

- `ListFoundationModels` API: discover **foundation models**
- `ListInferenceProfiles`: discover **inference profiles**.

- AWS CLI

```sh
# FM
aws bedrock list-foundation-models
# profiles
aws bedrock list-inference-profiles
# get info
aws bedrock get-foundation-model --model-identifier anthropic.claude-sonnet-4-20250514-v1:0
```

## Runtime APIs Families

- supports 4 families of runtime APIs

- **Invoke family**:
  - `InvokeModel` handles **synchronous, single-response** calls.
  - `InvokeModelWithResponseStream` returns responses as a **real-time stream**.
  - `InvokeModelWithBidirectionalStream` enables **full-duplex streaming** for interactive applications.
  - `AsyncInvoke` submits **long-running requests** asynchronously, **storing** output to Amazon S3.
  - use case:
    - **Single** transactions / **Large payloads**

- **Converse family**:
  - `Converse` provides a unified, model-agnostic interface for **synchronous multi-turn conversations**.
  - `ConverseStream` delivers the same experience with **streaming output**.
  - use case:
    - Multi-turn chat / standardizing

- **OpenAI-compatible family**:
  - `ChatCompletions` implements the **OpenAI Chat Completions interface**, enabling existing OpenAI-based integrations to run on Bedrock **with minimal changes**.
    - use case: OpenAI-compatible, **stateless multi-turn chat**
  - `Responses` API implements the **OpenAI Responses interface**, supporting **stateful, agentic interactions** with built-in **tool use** and **conversation history** management.
    - use case: OpenAI-compatible, **stateful conversations**

- **Messages family**:
  - `Messages` implements the **Anthropic Messages interface**, enabling existing Anthropic SDK-based integrations to run on Bedrock **with minimal changes**.
  - use case: Anthropic-native interface

---

### Specific API

- `StartAsyncInvoke`
  - an Amazon Bedrock Runtime API that allows callers to **submit a model invocation request** and immediately receive back an `invocationArn` without waiting for the model to finish processing.
  - The **job runs in the background**, and the output is written to a caller-specified **S3 bucket once complete**.
  - Callers can then **poll job status** using the companion `GetAsyncInvoke` and `ListAsyncInvokes` APIs.
  - use cases:
    - workloads involving large or latency-insensitive inputs
    - particularly video, audio, and bulk embedding generation

---

- `InvokeModelWithBidirectionalStream`
  - an Amazon Bedrock Runtime API that **establishes a persistent, full-duplex channel** between the caller and the model, **allowing audio data** to flow in both directions simultaneously and continuously.
  - can process **incoming audio** as it arrives and **stream** generated speech back in **near real-time**

- The interaction is structured around three phases:
  - `session initialization`: where the client sends configuration events to set up the stream,
  - `audio streaming`: where captured audio is encoded and sent as a continuous event stream,
  - `response streaming`: where the model simultaneously returns text transcriptions of user speech and **synthesized** audio output.

- **cannot** be used with Amazon Bedrock **API keys** and requires standard AWS credential-based authentication

---

## Endpoints

- supports two endpoints:
  - `bedrock-runtime`:
    - `bedrock-runtime.{region}.amazonaws.com` (recommended)
  - `bedrock-mantle`:
    - `bedrock-mantle.{region}.api.aws`

- When to choose each endpoint
  - Start with `bedrock-runtime` when you want to:
    - Call the `OpenAI-compatible Responses` or `Chat Completions APIs`, or the `Anthropic Messages API`.
    - Use the **Bedrock-native** `InvokeModel` or `Converse` APIs.
    - Use **Amazon Bedrock features** that are available only on this endpoint, such as `Guardrails` and `intelligent prompt routing`.
    - Use `cross-Region inference` to route requests across a **geography or globally**.
  - Use `bedrock-mantle` when you want to:
    - Build **agentic workflows** with server-side **tool use** or pre-configured tools, including `web search`.
    - Run `asynchronous` or **long-running inference workloads**, including `Responses` requests with `background=true`.
    - Create `Projects` or `Projects` and `workspaces` on the bedrock-mantle endpoint to isolate workloads and track cost and usage at the application level.

---

## Regional availability

- 3 options
- `In-Region`:
  - requests **never leave the AWS Region** you specify.
  - Data residency:
    - Strictly within **single-Region**
  - pricing:
    - Standard on-demand pricing for that Region
  - modelId format:
    - Direct model ID
    - e.g., `anthropic.claude-3-5-sonnet-20241022-v2:0`
  - use case:
    - Strict single-Region **compliance**;
    - **Provisioned Throughput** workloads

- `Geographic (Geo)`:
  - Bedrock **routes** your request to a **Region within a defined geography** (US, Canada, EU, Asia Pacific, Japan, Australia, or India), keeping data within that geography.
  - Use this when you have **data residency requirements tied to a geography**.
  - Data residency:
    - Within **geographic boundaries**
    - **prompts and outputs** may move within the geography but not outside it
  - Pricing:
    - Priced at **source** Region rates;
    - **no surcharge** for cross-Region routing
  - modelId format: Geography prefix + model ID:
    - e.g., `us.anthropic.claude-3-5-sonnet-20241022-v2:0`
  - Use case:
    - Data residency regulations scoped to a geography

- `Global`:
- Bedrock **routes** your request to a supported commercial Region **worldwide**.
- Data residency:
  - No geographic restrictions;
  - data may be processed in **any commercial Region**
- pricing:
  - Priced at **source** Region rates;
  - **no surcharge** for cross-Region routing
- modelId format: Global prefix + model ID
  - e.g., `global.anthropic.claude-3-5-sonnet-20241022-v2:0`
- use case:
  - Cost efficiency with no data residency constraints

---

## Model lifecycle

- 3 states: `Active`, `Legacy`, or `End-of-Life (EOL)`.
  - check the model card for details

- `Active`:
  - The model provider is **actively working** on this version.
- `Legacy`:
  - The model is **scheduled for retirement**.
  - **can keep using** the model, but you **should migrate** to an `Active` model before the EOL date.
  - can't create a new `Provisioned Throughput` for models in the Legacy state.

- `EOL`
  - After the EOL date, the model is **removed from all AWS Regions** and requests made to it will **fail**, unless there is a private arrangement between you and the provider for continued access.
  - Migrate to an Active model before the EOL date; migration will not happen automatically.

---

## IAM policy

- `bedrock-runtime` endpoint
  - either IAM role: `AmazonBedrockFullAccess`
  - or policy:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "ModelInvocationPermissions",
      "Effect": "Allow",
      "Action": [
        "bedrock:InvokeModel",
        "bedrock:InvokeModelWithResponseStream",
        "bedrock:GetInvoke",
        "bedrock:CancelInvoke",
        "bedrock:DeleteInvoke",
        "bedrock:GetInferenceProfile",
        "bedrock:ListInferenceProfiles",
        "bedrock:RenderPrompt",
        "bedrock:GetCustomModel",
        "bedrock:ListCustomModels",
        "bedrock:GetImportedModel",
        "bedrock:ListImportedModels",
        "bedrock:GetProvisionedModelThroughput",
        "bedrock:ListProvisionedModelThroughputs",
        "bedrock:GetGuardrail",
        "bedrock:ListGuardrails",
        "bedrock:ApplyGuardrail"
      ],
      "Resource": "*"
    }
  ]
}
```

---

## Configuration

### inference parameters

- used to change the **pool of possible outputs** that the model considers during generation, or they can **limit** the final response.

- `Temperature`
  - Affects the **shape of the probability distribution** for the predicted output and influences the **likelihood** of the model selecting lower-probability outputs.
    - **lower** value: higher-probability output, more **deterministic** responses
    - **higher** value: lower-probability outputs, more **random** responses

- `Top K`
  - The **number** of most-likely **candidates** that the model considers for the next token.
    - **lower** value: **fewer** candidate tokens
    - **higher** value: **more** candidate tokens

- `Top P`
  - The **percentage** of most-likely **candidates** that the model considers for the next token.
    - **lower** value: a **smaller share** of the cumulative probability distribution.
    - **higher** value: a **larger share** of the distribution, which allows **less likely outputs**.

---

- **Response length**: specify the minimum or maximum number of tokens to return
- **Penalties**: Specify the degree to which to penalize outputs
- **Stop sequences**: Specify **sequences of characters that stop** the model from generating further tokens.
  - If the model generates a stop sequence that you specify, it will **stop generating after** that sequence.

---

### Structured outputs

- 2 complementary mechanisms:
- `JSON Schema` output format
  - For `InvokeModel` API with Anthropic Claude models, use the `output_config.format` request field.
  - With **open weight models**, use the `response_format` request field.
  - For `Converse` APIs, use the `outputConfig.textFormat` request field.
- Strict `tool use`
  - Add the `strict: true` flag to **tool definitions** to enable schema validation on tool names and inputs.

- example:

```json
{
  "messages": [
    {
      "role": "user",
      "content": [
        {
          "text": "Given the following unstructured data, extract it into the provided structure."
        },
        {
          "text": "..."
        }
      ]
    }
  ],
  "outputConfig": {
    "textFormat": {
      "type": "json_schema",
      "structure": {
        "jsonSchema": {
          "schema": "{\"type\": \"object\", \"properties\": {\"title\": {\"type\": \"string\", \"description\": \"title\"}, \"summary\": {\"type\": \"string\", \"description\": \"summary\"}, \"next_steps\": {\"type\": \"string\", \"description\": \"next steps\"}}, \"required\": [\"title\", \"summary\", \"next_steps\"], \"additionalProperties\": false}",
          "name": "data_extraction",
          "description": "Extract structured data from unstructured text"
        }
      }
    }
  }
}
```

---

### Latency-optimized inference

- can set the `Latency` parameter to `optimized` while calling the Amazon Bedrock runtime API.
  - `standard`: default, served by standard inference.

```json
"performanceConfig" : {
    "latency" : "standard | optimized"
}
```

- When **reach the usage quota** for latency optimization for a model,
  - serve the request with `Standard` latency.
  - the request will be **charged** at `Standard` latency rates.
- Audit:
  - visible in API response
  - visible in `AWS CloudTrail` logs
- metrics:
  - `Amazon CloudWatch` logs under `model-ids+latency-optimized`.

---

## `Invoke` API

- `InvokeModel`:
  - Submit a **prompt** and generate a **response**.
  - The **request body** is **model-specific**.
  - To generate streaming responses, use `InvokeModelWithResponseStream`.

- `StartAsyncInvoke`:
  - Submit a **prompt** and generate a **response asynchronously** that can be retrieved later.
  - Used to generate videos.

---

### Example: CLI - `invoke-model`

```sh
aws bedrock-runtime invoke-model \
  --model-id amazon.nova-lite-v1:0 \
  --region us-east-1 \
  --cli-binary-format raw-in-base64-out \
  --body '{
    "messages": [
      {
        "role": "user",
        "content": [{"text": "Explain AWS IAM in two sentences."}]
      }
    ],
    "inferenceConfig": {
      "maxTokens": 512,
      "temperature": 0.5,
      "topP": 0.9
    }
  }' \
  response.json

# {
#     "contentType": "application/json"
# }

ls response.json
cat response.json
# {"output":{"message":{"content":[{"text":"AWS Identity and Access Management (IAM) is a web service that helps you securely control access to AWS resources for your users. It allows you to manage users, security credentials such as access keys, and permissions that control which AWS services and resources they can access."}],"role":"assistant"}},"stopReason":"end_turn","usage":{"inputTokens":8,"outputTokens":53,"totalTokens":61,"cacheReadInputTokenCount":0,"cacheWriteInputTokenCount":0}}
```

---

### Example: boto3 - `invoke_model`

```py
# invokeModel.py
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
```

```sh
python3 invokeModel.py
# - A webhook is an automated message sent from a server when a specific event occurs, providing real-time information to other applications.
# - It allows for communication between different web services without the need for constant polling, enhancing efficiency.
# - Webhooks are commonly used in various applications like payment processing, notifications, and data synchronization.
```

---

### Example: boto3 - `invoke_model_with_response_stream`

```py
# invokeStream.py
import json
import boto3

client = boto3.client("bedrock-runtime", region_name="us-east-1")

body = {
    "messages": [{"role": "user", "content": [{"text": "Explain event-driven architecture in three short bullets."}]}],
    "inferenceConfig": {"max_new_tokens": 512, "temperature": 0.7},
}

response = client.invoke_model_with_response_stream(
    modelId="amazon.nova-lite-v1:0",
    body=json.dumps(body),
)

# streaming
for event in response["body"]:
    data = json.loads(event["chunk"]["bytes"])
    if "contentBlockDelta" in data:
        print(data["contentBlockDelta"]["delta"]["text"], end="", flush=True)
print()
```

```sh
python3 invokeStream.py
# - **Decentralized Communication**: In an event-driven architecture, components communicate with each other through events. This allows for a more modular and scalable system where different parts of the application can respond to events independently.

# - **Asynchronous Processing**: Components react to events asynchronously, meaning they can process events at their own pace. This decoupling of components helps improve responsiveness and allows for better handling of high loads.

# - **Flexibility and Scalability**: Event-driven systems are highly flexible and scalable. New components can be added or modified with minimal changes to the existing architecture, making it easier to adapt to evolving requirements and technologies.
```

---

## `Converse` API

### Example: boto3 - `converse`

```py
# converse.py
import boto3

client = boto3.client("bedrock-runtime", region_name="us-east-1")

response = client.converse(
    modelId="anthropic.claude-sonnet-4-5-20250929-v1:0",  # use a model ID or inference profile available in your account
    messages=[{"role": "user", "content": [{"text": "Explain AWS Bedrock in one sentence."}]}],
    inferenceConfig={"maxTokens": 256, "temperature": 0.3},
)

print(response["output"]["message"]["content"][0]["text"])
print(response["usage"])  # inputTokens, outputTokens
```

```sh
python3 converse.py
# AWS Bedrock is a service that provides a foundation for building, deploying, and scaling high-quality, secure, and responsible generative models on Amazon Web Services.
```
