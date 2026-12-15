# Bedrock Observability

[Back](../README.md)

- [Bedrock Observability](#bedrock-observability)
  - [Monitor the bedrock-runtime endpoint](#monitor-the-bedrock-runtime-endpoint)
  - [Model Invocation Logging](#model-invocation-logging)
    - [Set up an Amazon S3 destination](#set-up-an-amazon-s3-destination)
    - [Set up an CloudWatch Logs destination](#set-up-an-cloudwatch-logs-destination)
      - [CloudWatch Logs Insights query](#cloudwatch-logs-insights-query)
    - [CloudWatch metrics](#cloudwatch-metrics)
    - [Model invocation logging CloudWatch metrics](#model-invocation-logging-cloudwatch-metrics)
  - [Diagnose InvocationLatency increases using `output tokens per second (OTPS)`](#diagnose-invocationlatency-increases-using-output-tokens-per-second-otps)
    - [How InvocationLatency, TimeToFirstToken, and OTPS relate](#how-invocationlatency-timetofirsttoken-and-otps-relate)
    - [Create a CloudWatch alarm on OTPS](#create-a-cloudwatch-alarm-on-otps)
  - [Monitor Amazon Bedrock API calls using `CloudTrail`](#monitor-amazon-bedrock-api-calls-using-cloudtrail)
    - [data events](#data-events)
    - [management events](#management-events)
  - [Lab: Enable Model Invocation Logging with CloudWatch](#lab-enable-model-invocation-logging-with-cloudwatch)
    - [AWS CLI](#aws-cli)
    - [Terraform](#terraform)

---

## Monitor the bedrock-runtime endpoint

- the API operation calling `bedrock-runtime.region.amazonaws.com` endpoint

---

## Model Invocation Logging

- `model invocation logging`
  - can collect the full **request data**, **response data**, and **metadata** associated with supported calls performed in your account in a Region.

- **destination resources** to publish log data
  - Only destinations from the same account and **Region** are supported.
  - e.g.,
    - `Amazon CloudWatch Logs`
      - data can be **queried** using `CloudWatch Logs Insights`, and can be further streamed to various services in real-time using `CloudWatch Logs`.
    - `Amazon Simple Storage Service (Amazon S3)`
      - The data can be **queried** using Amazon S3 Select and `Amazon Athena`, and can be catalogued for ETL using `AWS Glue`.
      - The data can be loaded into `OpenSearch` service, or be processed by any `Amazon EventBridge` targets.
      - For **large input and output data** or **binary image** outputs, only `Amazon S3` is supported.

- by default, **disabled**
  - After enabled, logs are stored **until the logging configuration is deleted**.

---

### Set up an Amazon S3 destination

- Add a bucket policy
- example:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AmazonBedrockLogsWrite",
      "Effect": "Allow",
      "Principal": {
        "Service": "bedrock.amazonaws.com"
      },
      "Action": ["s3:PutObject"],
      "Resource": [
        "arn:aws:s3:::bucketName/prefix/AWSLogs/123456789012/BedrockModelInvocationLogs/*"
      ],
      "Condition": {
        "StringEquals": {
          "aws:SourceAccount": "123456789012"
        },
        "ArnLike": {
          "aws:SourceArn": "arn:aws:bedrock:us-east-1:123456789012:*"
        }
      }
    }
  ]
}
```

---

### Set up an CloudWatch Logs destination

- Create a `CloudWatch log group` where the logs will be published.
- Create an `IAM role` with the following permissions for CloudWatch Logs.
- `Trusted entity`

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Service": "bedrock.amazonaws.com"
      },
      "Action": "sts:AssumeRole",
      "Condition": {
        "StringEquals": {
          "aws:SourceAccount": "123456789012"
        },
        "ArnLike": {
          "aws:SourceArn": "arn:aws:bedrock:us-east-1:123456789012:*"
        }
      }
    }
  ]
}
```

---

- `Role policy`

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["logs:CreateLogStream", "logs:PutLogEvents"],
      "Resource": "arn:aws:logs:us-east-1:123456789012:log-group:logGroupName:log-stream:aws/bedrock/modelinvocations"
    }
  ]
}
```

---

#### CloudWatch Logs Insights query

- To break down token usage by `IAM principal` without using request metadata, group on identity.arn.
- CloudWatch Logs Insights query lists callers by their total input tokens:

```sql
fields identity.arn as principal,
       input.inputTokenCount as inTokens,
       output.outputTokenCount as outTokens
| stats sum(inTokens) as totalInput,
        sum(outTokens) as totalOutput,
        count() as calls
        by principal
| sort totalInput desc
```

---

### CloudWatch metrics

- runtime metrics

| Metric name                 | Unit         |
| --------------------------- | ------------ |
| `Invocations`               | Count        |
| `InvocationLatency`         | MilliSeconds |
| `InvocationClientErrors`    | Count        |
| `InvocationServerErrors`    | Count        |
| `InvocationThrottles`       | Count        |
| `InputTokenCount`           | Count        |
| `LegacyModelInvocations`    | Count        |
| `OutputTokenCount`          | Count        |
| `OutputImageCount`          | Count        |
| `TimeToFirstToken`          | MilliSeconds |
| `EstimatedTPMQuotaUsage`    | Count        |
| `CacheReadInputTokenCount`  | Count        |
| `CacheWriteInputTokenCount` | Count        |

---

### Model invocation logging CloudWatch metrics

- For each delivery success or failure attempt, the following Amazon CloudWatch metrics are emitted under the namespace AWS/Bedrock, and Across all model IDs dimension:
- `ModelInvocationLogsCloudWatchDeliverySuccess`
- `ModelInvocationLogsCloudWatchDeliveryFailure`
- `ModelInvocationLogsS3DeliverySuccess`
- `ModelInvocationLogsS3DeliveryFailure`
- `ModelInvocationLargeDataS3DeliverySuccess`
- `ModelInvocationLargeDataS3DeliveryFailure`

---

## Diagnose InvocationLatency increases using `output tokens per second (OTPS)`

- The `InvocationLatency` metric reports the wall-clock time of an inference request,
  - from when the **request is received**
  - to when the **last output token is produced**.
- By itself, this metric cannot tell you why latency increased. The same elevated value can result from two different conditions:
  - The model is **generating tokens more slowly** — a **service-side throughput change**.
  - The model is **generating more tokens per request** — a workload change such as a longer prompt, an updated system prompt, or a model update that produces longer responses.

- `Output tokens per second (OTPS)` isolates the **throughput component**
  - you can **alarm on service-side degradation** without producing false positives when output length grows.

---

### How InvocationLatency, TimeToFirstToken, and OTPS relate

- An inference request passes through **two compute-bound stages** on the model host:
  - `Prefill`.
    - The model **processes the entire input prompt** in a single forward pass and **produces the first output** token.
    - The duration of this stage scales primarily with **input length** and is the main driver of `TimeToFirstToken`.
  - `Decode`.
    - The model **generates each subsequent output token** sequentially, one token per forward pass.
    - The total time of this stage scales with the **number of output tokens**.
    - **Per-token decode time** is fairly stable for a given model and host load, which is what makes `OTPS` a useful throughput signal.

```
InvocationLatency (ms) = TimeToFirstToken (ms) + (OutputTokenCount / OTPS) * 1000

OTPS = OutputTokenCount / (InvocationLatency - TimeToFirstToken) * 1000
```

- `output tokens per second (OTPS)`
  - A **stable** OTPS over time indicates that the model is **generating at expected throughput**, even if InvocationLatency is elevated due to longer prompts or longer responses.
  - A **drop** in OTPS indicates a **model-side throughput change**, which is the signal you typically want to alarm on.

---

### Create a CloudWatch alarm on OTPS

- Use a `static threshold alarm` when you have an **established baseline** `OTPS` for your model, for example from benchmarking or historical traffic.
- Use an `anomaly detection alarm` when **workload patterns vary over time** and you want the threshold to adapt automatically.
  - Anomaly detection **requires sufficient historical data** (at least two weeks) to build an accurate model. For new deployments, start with a static threshold.

---

## Monitor Amazon Bedrock API calls using `CloudTrail`

- integrated with `AWS CloudTrail`, a service that provides a **record of actions taken by a user, role, or an AWS service in Amazon Bedrock**.
- `CloudTrail` captures **all API calls** for Amazon Bedrock as events.
  - If you **create a trail**, you can enable continuous **delivery** of CloudTrail events to an `Amazon S3 bucket`, including events for Amazon Bedrock.
- can determine the **request** that was made to Amazon Bedrock, the **IP address** from which the request was made, **who** made the request, **when** it was made, and additional **details**.

---

### data events

- `Data events` / `data plane operations`
  - provide information about the resource **operations performed on or in a resource** (for example, reading or writing to an Amazon S3 object).
  - CloudTrail **doesn’t log** by default.
- Event of Bedrock API as data events
  - `InvokeModelWithBidirectionalStream`, `GetAsyncInvoke`, and `StartAsyncInvokes`
  - Agents for Amazon Bedrock Runtime API operations

---

### management events

- `Management events` / `control plane operations`
  - provide information about management operations that are performed on resources in your AWS account.
  - CloudTrail logs management event API operations **by default**.

- including:
  - `InvokeModel`, `InvokeModelWithResponseStream`, `Converse`, and `ConverseStream`
  - etc

---

## Lab: Enable Model Invocation Logging with CloudWatch

### AWS CLI

- Set variables

```sh
REGION=us-east-1
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
LOG_GROUP=/aws/bedrock/modelinvocations
ROLE_NAME=bedrock-invocation-logging-role
```

- Create the CloudWatch log group

```sh
aws logs create-log-group \
    --log-group-name $LOG_GROUP \
    --region $REGION

# optional: limit retention
aws logs put-retention-policy \
    --log-group-name $LOG_GROUP \
    --retention-in-days 7 \
    --region $REGION
```

- Create the IAM role (trust policy)

```sh
cat > trust-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": { "Service": "bedrock.amazonaws.com" },
      "Action": "sts:AssumeRole",
      "Condition": {
        "StringEquals": { "aws:SourceAccount": "$ACCOUNT_ID" },
        "ArnLike": { "aws:SourceArn": "arn:aws:bedrock:$REGION:$ACCOUNT_ID:*" }
      }
    }
  ]
}
EOF

aws iam create-role \
    --role-name $ROLE_NAME \
    --assume-role-policy-document file://trust-policy.json

# confirm
aws iam get-role --role-name $ROLE_NAME --query Role.Arn --output text
# arn:aws:iam::099139718958:role/bedrock-invocation-logging-role
```

- Attach the role policy

```sh
cat > role-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["logs:CreateLogStream", "logs:PutLogEvents"],
      "Resource": "arn:aws:logs:$REGION:$ACCOUNT_ID:log-group:$LOG_GROUP:log-stream:aws/bedrock/modelinvocations"
    }
  ]
}
EOF

aws iam put-role-policy \
    --role-name $ROLE_NAME \
    --policy-name bedrock-invocation-logging-policy \
    --policy-document file://role-policy.json
```

- Enable model invocation logging

```sh
ROLE_ARN=$(aws iam get-role --role-name $ROLE_NAME --query Role.Arn --output text)

cat > logging-config.json <<EOF
{
  "cloudWatchConfig": {
    "logGroupName": "$LOG_GROUP",
    "roleArn": "$ROLE_ARN"
  },
  "textDataDeliveryEnabled": true,
  "imageDataDeliveryEnabled": true,
  "embeddingDataDeliveryEnabled": true
}
EOF

# IAM role may take a few seconds to propagate; retry if validation fails
aws bedrock put-model-invocation-logging-configuration \
    --logging-config file://logging-config.json \
    --region $REGION
```

- Verify the configuration

```sh
aws bedrock get-model-invocation-logging-configuration --region $REGION
# {
#     "loggingConfig": {
#         "cloudWatchConfig": {
#             "logGroupName": "/aws/bedrock/modelinvocations",
#             "roleArn": "arn:aws:iam::099139718958:role/bedrock-invocation-logging-role"
#         },
#         "textDataDeliveryEnabled": true,
#         "imageDataDeliveryEnabled": true,
#         "embeddingDataDeliveryEnabled": true,
#         "videoDataDeliveryEnabled": true
#     }
# }
```

![enable_model_invocation_logging](./img/enable_model_invocation_logging.png)

---

- Generate a log entry by invoking a model

```sh
MODEL_ID=amazon.nova-lite-v1:0

aws bedrock-runtime converse \
    --model-id $MODEL_ID \
    --messages '[{"role":"user","content":[{"text":"Hello, what is Amazon Bedrock?"}]}]' \
    --region $REGION
```

- View the logs

```sh
# live tail
aws logs tail $LOG_GROUP --follow --region $REGION
# {"timestamp":"2026-12-15T04:21:09Z","accountId":"099139718958","region":"us-east-1","requestId":"ae2d45c1-ee4c-4101-a9cd-8cd037624155","operation":"Converse","modelId":"amazon.nova-lite-v1:0","input":{"inputContentType":"application/json","inputBodyJson":{"messages":[{"role":"user","content":[{"text":"Hello, what is Amazon Bedrock?"}]}]},"inputTokenCount":8},"output":{"outputContentType":"application/json","outputBodyJson":{"output":{"message":{"role":"assistant","content":[{"text":"Amazon Bedrock is a service offered by Amazon Web Services (AWS) that simplifies the process of building, sharing, and scaling generative AI applications. Launched in November 2023, Bedrock provides a foundation for developers to create and deploy AI models without needing to manage the underlying infrastructure.\n\n### Key Features of Amazon Bedrock:\n\n1. **Foundation Models**: Bedrock offers access to high-quality foundation models from AWS and partner companies, including AI21 Labs, Anthropic, Cohere, and more. These models can be fine-tuned to suit specific needs.\n\n2. **Easy Access**: Developers can easily access and use these models through a simple API, enabling quick integration into applications.\n\n3. **Scalability**: Bedrock is designed to handle large-scale workloads, allowing developers to scale their AI applications as needed.\n\n4. **Cost Efficiency**: With Bedrock, developers can pay only for what they use, optimizing costs while maintaining high performance.\n\n5. **Security and Compliance**: Bedrock adheres to AWS's robust security and compliance standards, ensuring that sensitive data is protected.\n\n6. **Integration**: Bedrock integrates with other AWS services, making it easy to incorporate AI capabilities into existing workflows and applications.\n\n7. **Model Customization**: Developers can customize and fine-tune foundation models to better fit their specific use cases.\n\n### Use Cases:\n\n- **Natural Language Processing (NLP)**: Tasks like text summarization, sentiment analysis, and language translation.\n- **Image and Video Generation**: Creating and manipulating visual content.\n- **Recommendation Systems**: Personalized suggestions for users.\n- **Chatbots and Virtual Assistants**: Enhancing conversational AI capabilities.\n\nAmazon Bedrock aims to democratize the use of generative AI by providing a robust platform that lowers the barriers to entry for developing and deploying AI applications."}]}},"stopReason":"end_turn","metrics":{"latencyMs":2294},"usage":{"inputTokens":8,"outputTokens":369,"totalTokens":377}},"outputTokenCount":369},"identity":{"arn":"arn:aws:iam::099139718958:user/wenhaofang"},"projectArn":"arn:aws:bedrock:us-east-1:099139718958:project/default","schemaType":"ModelInvocationLog","schemaVersion":"1.0"}

# or query recent events
aws logs filter-log-events \
    --log-group-name $LOG_GROUP \
    --max-items 5 \
    --region $REGION

# {
#     "events": [
#         {
#             "logStreamName": "aws/bedrock/modelinvocations",
#             "timestamp": 1797308069814,
#             "message": "Permissions are correctly set for Amazon Bedrock logs.",
#             "ingestionTime": 1797308069909,
#             "eventId": "40081309308184902509657014871866976305589646858140909568"
#         },
#         {
#             "logStreamName": "aws/bedrock/modelinvocations",
#             "timestamp": 1797308469000,
#             "message": "{\"timestamp\":\"2026-12-15T04:21:09Z\",\"accountId\":\"099139718958\",\"region\":\"us-east-1\",\"requestId\":\"ae2d45c1-ee4c-4101-a9cd-8cd037624155\",\"operation\":\"Converse\",\"modelId\":\"amazon.nova-lite-v1:0\",\"input\":{\"inputContentType\":\"application/json\",\"inputBodyJson\":{\"messages\":[{\"role\":\"user\",\"content\":[{\"text\":\"Hello, what is Amazon Bedrock?\"}]}]},\"inputTokenCount\":8},\"output\":{\"outputContentType\":\"application/json\",\"outputBodyJson\":{\"output\":{\"message\":{\"role\":\"assistant\",\"content\":[{\"text\":\"Amazon Bedrock is a service offered by Amazon Web Services (AWS) that simplifies the process of building, sharing, and scaling generative AI applications. Launched in November 2023, Bedrock provides a foundation for developers to create and deploy AI models without needing to manage the underlying infrastructure.\\n\\n### Key Features of Amazon Bedrock:\\n\\n1. **Foundation Models**: Bedrock offers access to high-quality foundation models from AWS and partner companies, including AI21 Labs, Anthropic, Cohere, and more. These models can be fine-tuned to suit specific needs.\\n\\n2. **Easy Access**: Developers can easily access and use these models through a simple API, enabling quick integration into applications.\\n\\n3. **Scalability**: Bedrock is designed to handle large-scale workloads, allowing developers to scale their AI applications as needed.\\n\\n4. **Cost Efficiency**: With Bedrock, developers can pay only for what they use, optimizing costs while maintaining high performance.\\n\\n5. **Security and Compliance**: Bedrock adheres to AWS's robust security and compliance standards, ensuring that sensitive data is protected.\\n\\n6. **Integration**: Bedrock integrates with other AWS services, making it easy to incorporate AI capabilities into existing workflows and applications.\\n\\n7. **Model Customization**: Developers can customize and fine-tune foundation models to better fit their specific use cases.\\n\\n### Use Cases:\\n\\n- **Natural Language Processing (NLP)**: Tasks like text summarization, sentiment analysis, and language translation.\\n- **Image and Video Generation**: Creating and manipulating visual content.\\n- **Recommendation Systems**: Personalized suggestions for users.\\n- **Chatbots and Virtual Assistants**: Enhancing conversational AI capabilities.\\n\\nAmazon Bedrock aims to democratize the use of generative AI by providing a robust platform that lowers the barriers to entry for developing and deploying AI applications.\"}]}},\"stopReason\":\"end_turn\",\"metrics\":{\"latencyMs\":2294},\"usage\":{\"inputTokens\":8,\"outputTokens\":369,\"totalTokens\":377}},\"outputTokenCount\":369},\"identity\":{\"arn\":\"arn:aws:iam::099139718958:user/wenhaofang\"},\"projectArn\":\"arn:aws:bedrock:us-east-1:099139718958:project/default\",\"schemaType\":\"ModelInvocationLog\",\"schemaVersion\":\"1.0\"}",
#             "ingestionTime": 1797308474622,
#             "eventId": "40081318210330175330302344738211701336061239916959236096"
#         }
#     ],
#     "searchedLogStreams": []
# }
```

- Clean up

```sh
# disable logging
aws bedrock delete-model-invocation-logging-configuration --region $REGION

aws logs delete-log-group --log-group-name $LOG_GROUP --region $REGION
aws iam delete-role-policy --role-name $ROLE_NAME --policy-name bedrock-invocation-logging-policy
aws iam delete-role --role-name $ROLE_NAME
```

### Terraform

- Terraform code: `07_bedrock_observability.tf`
  - `aws_cloudwatch_log_group`: log group `/aws/bedrock/modelinvocations`
  - `aws_iam_role` + `aws_iam_role_policy`: role Bedrock assumes to write logs
  - `aws_bedrock_model_invocation_logging_configuration`: enables the logging

```sh
terraform -chdir=terraform/project init
terraform -chdir=terraform/project apply

# verify
aws bedrock get-model-invocation-logging-configuration --region us-east-1
# {
#     "loggingConfig": {
#         "cloudWatchConfig": {
#             "logGroupName": "/aws/bedrock/modelinvocations",
#             "roleArn": "arn:aws:iam::099139718958:role/aws-bedrock-note-dev-bedrock-invocation-logging"
#         },
#         "textDataDeliveryEnabled": true,
#         "imageDataDeliveryEnabled": false,
#         "embeddingDataDeliveryEnabled": false,
#         "videoDataDeliveryEnabled": false
#     }
# }

# Generate a log entry by invoking a model
MODEL_ID=amazon.nova-lite-v1:0

aws bedrock-runtime converse \
    --model-id $MODEL_ID \
    --messages '[{"role":"user","content":[{"text":"Hello, what is Amazon Bedrock?"}]}]' \
    --region $REGION

# log group name
LOG_GROUP=$(terraform -chdir=terraform/project output -raw bedrock_invocation_log_group)
aws logs tail $LOG_GROUP --follow --region us-east-1

# clean up
terraform -chdir=terraform/project destroy
```

---
