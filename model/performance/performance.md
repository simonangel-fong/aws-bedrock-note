# Bedrock Performance

[Back](../../README.md)

- [Bedrock Performance](#bedrock-performance)
  - [Capacity](#capacity)
    - [capacity options](#capacity-options)
      - [On-Demand: Standard](#on-demand-standard)
      - [On-Demand: Flex](#on-demand-flex)
      - [On-Demand: Priority](#on-demand-priority)
      - [Reserved Tier](#reserved-tier)
      - [Batch](#batch)
    - [Lab: invoke with On-Demand flex capacity](#lab-invoke-with-on-demand-flex-capacity)
      - [with cli](#with-cli)
      - [with boto3](#with-boto3)
      - [Cross-Region Inference](#cross-region-inference)
    - [Limits \& Quotas](#limits--quotas)
    - [Optimization Strategies](#optimization-strategies)
    - [Provisioned Throughput](#provisioned-throughput)
  - [Prompt caching](#prompt-caching)
  - [Batch Inference](#batch-inference)
    - [Lab: simple batch inference](#lab-simple-batch-inference)
    - [Set variables](#set-variables)
      - [Upload the input to S3](#upload-the-input-to-s3)
      - [Create the service role](#create-the-service-role)
      - [Create the batch job](#create-the-batch-job)
      - [Monitor the job](#monitor-the-job)
      - [Retrieve the output](#retrieve-the-output)
      - [Clean up](#clean-up)
  - [Inference profiles](#inference-profiles)
    - [Lab: Create an application inference profile](#lab-create-an-application-inference-profile)
      - [Set variables](#set-variables-1)
      - [Create](#create)
      - [List](#list)
      - [Get](#get)
    - [Invoke with the profile](#invoke-with-the-profile)
      - [Delete](#delete)
  - [Cross-region Inference](#cross-region-inference-1)
    - [SCPs](#scps)

---

## Capacity

- capacity options
  - on-demand tiers (Flex, Priority, Standard)
  - reserved tier,
  - batch processing,
  - and cross-region inference

---

### capacity options

- `on-demand` quota for a model is **shared across** the "priority", "default", and "flex" service tiers.
- `reserved` tier capacity reservation is **separate from** your `on-demand` quota.

#### On-Demand: Standard

- `On-Demand: Standard`
  - **Features**:
    - **Balanced** cost and performance (most **common** choice)
    - Moderate **throughput** guarantees
    - **Standard `SLA`**
  - **use case**:
    - **Regular** production workloads
  - **Scenario**:
    - Standard production
  - **configuration**:
    - default
    - parameter: `"service_tier": "default"`

---

#### On-Demand: Flex

- `On-Demand: Flex`
  - **Featuress**:
    - Lowest **cost** per token
    - **Best-effort** availability (no SLA)
    - May experience **throttling**
  - **Use case**:
    - Sporadic, **low-volume** workloads
  - **Scenario**:
    - Development/testing
  - **configuration**:
    - default
    - parameter: `"service_tier": "flex"`

---

#### On-Demand: Priority

- `On-Demand: Priority`
  - **features**:
    - **Highest** on-demand **cost**
    - **Premium throughput** allocation & reduced throttling
    - **Enhanced** `SLA`
  - **use case**:
    - High-priority, **latency-sensitive** apps
  - **Scenario**:
    - Critical user-facing apps
  - **configuration**:
    - parameter: `"service_tier": "priority"`

---

#### Reserved Tier

- `Reserved Tier`
  - **features**:
    - **Dedicated reserved** `model units` with **guaranteed capacity**
    - **Predictable** performance
    - Requires 1- or 3-month **commitments**
  - **use cases**:
    - **Consistent**, high-volume workloads
  - **Scenario**:
    - Steady high-volume load
  - **configuration**:
    - parameter: `"service_tier": "reserved"`

---

#### Batch

- `Batch`
  - **features**:
    - **50% cost** savings vs. On-Demand (ideal for bulk inference)
    - **Lower priority** than On-Demand; runs as capacity allows
    - **Best-effort** completion (**not guaranteed**)
    - **24-hour** default **timeout** (configurable up to **168 hours**)
  - **use case**:
    - **Large-scale**, non-time-sensitive processing
  - **Scenario**:
    - Bulk data processing

---

### Lab: invoke with On-Demand flex capacity

#### with cli

```sh
aws bedrock-runtime invoke-model \
  --model-id us.amazon.nova-pro-v1:0 \
  --service-tier flex \
  --content-type application/json \
  --accept application/json \
  --cli-binary-format raw-in-base64-out \
  --body '{
    "messages": [
      {
        "role": "user",
        "content": [{"text": "Summarize the benefits of async processing in three bullet points."}]
      }
    ],
    "inferenceConfig": {
      "maxTokens": 300,
      "temperature": 0.5
    }
  }' \
  model/cap_perform/lab_flex/cli-response.json

cat model/cap_perform/lab_flex/cli-response.json
# {"output":{"message":{"content":[{"text":"Certainly! Here are three key benefits of asynchronous processing:\n\n1. **Improved Efficiency and Throughput**:\n   - Asynchronous processing allows multiple tasks to be executed concurrently, maximizing resource utilization and reducing idle time. This leads to higher overall throughput and more efficient use of system resources.\n\n2. **Enhanced Responsiveness**:\n   - By enabling operations to run in the background without blocking the main thread, asynchronous processing improves the responsiveness of applications. This is particularly crucial for user interfaces, where asynchronous tasks prevent the application from becoming unresponsive during long-running operations.\n\n3. **Scalability**:\n   - Asynchronous processing facilitates better scalability, especially in web applications and services. It allows servers to handle a larger number of requests simultaneously by freeing up threads to serve new requests while others are waiting for I/O operations to complete."}],"role":"assistant"}},"stopReason":"end_turn","usage":{"inputTokens":13,"outputTokens":167,"totalTokens":180,"cacheReadInputTokenCount":0,"cacheWriteInputTokenCount":0}}
```

---

#### with boto3

- key snippet

```py
response = client.invoke_model(
    modelId="us.amazon.nova-pro-v1:0",
    body=json.dumps(payload),
    serviceTier="flex",
)
```

```sh
python3 model/cap_perform/lab_flex/invoke_flex.py

# Certainly! Here are three key benefits of asynchronous processing:

# - **Improved Responsiveness**: Asynchronous processing allows applications to continue performing other tasks while waiting for external operations (like I/O or network requests) to complete. This enhances the overall responsiveness and user experience, as the application can remain interactive even during long-running operations.

# - **Increased Throughput**: By enabling multiple operations to overlap, asynchronous processing can lead to better utilization of system resources. This can result in higher throughput, as the system can handle more tasks in a given period without idling.

# - **Scalability**: Asynchronous processing facilitates better scalability, especially in environments with high concurrency. It allows applications to manage a larger number of simultaneous requests efficiently, reducing the need for additional resources like threads or processes, which can be costly and complex to manage.

# latency: 2.13s
# usage: {'inputTokens': 13, 'outputTokens': 167, 'totalTokens': 180, 'cacheReadInputTokenCount': 0, 'cacheWriteInputTokenCount': 0}
```

---

#### Cross-Region Inference

- `Cross-Region Inference`
  - **use cases**:
    - Workloads **flexible** on processing **location**
  - **Features**:
    - **Dynamically routes** requests across Regions in an inference profile
    - Uses **On-Demand pricing** (lowers token costs on select global profiles)
  - **Scenario**:
    - Mission-critical uptime

---

### Limits & Quotas

- ref: https://docs.aws.amazon.com/bedrock/latest/userguide/capacity-limits-cost-optimization.html
- rpm = Requests Per Minute
- TPM = Tokens Per Minute

---

### Optimization Strategies

- Choose the Right `On-Demand Tier`
  - Start with `Standard` for **most workloads**
  - Downgrade to `Flex` for **dev/test environments**
  - Upgrade to `Priority` only when **throttling** impacts users
  - Monitor `CloudWatch` **throttle metrics** to inform decisions

- Transition to `Reserved Tier`
  - When **consistent load** exceeds **40%** of on-demand costs
  - Calculate break-even: (Monthly on-demand cost) vs (Reserved commitment)
  - Use **1-month commitment** initially
  - Reserved tier can work alongside any on-demand tier

- Use `Batch` for
  - **Training data** generation
  - Content **moderation backlogs**
  - **Report** generation
  - **Data enrichment** pipelines

- Combine Approaches
  - `Reserved tier` for **baseline** traffic
  - `Standard on-demand` for moderate **bursts**
  - `Priority on-demand` for **critical peak periods**
  - `Batch` for **offline processing**
  - Use `Cross-Region inference` for workloads that can be processed **outside a single Region**.

- Cost Monitoring
  - Compare tier costs: Flex < Standard < Priority
  - Track tokens per request (**optimize prompts**)
  - Use `CloudWatch metrics` for use and throttling
  - Set **billing alarms** for unexpected spikes
  - Review reserved tier use monthly
  - Evaluate tier upgrades only when throttling occurs

---

### Provisioned Throughput

- `Throughput`:
  - the **number and rate of inputs and outputs** that a model **processes and returns**.
  - can **purchase** `Provisioned Throughput` to provision a **higher level of throughput** for a model **at a fixed cost**.
    - If you **customized** a model, you must purchase `Provisioned Throughput` to be able to use it.

- **billed hourly**, depends on the following factors:
  - **the model**
  - the number of `Model Units (MUs)` that you specify for the Provisioned Throughput.
    - An `MU` delivers a specific throughput level for the specified model.
    - The throughput level of an MU specifies the following:
      - The **number of input tokens** that an MU can process across all requests within a span of one minute.
      - The **number of output tokens** that an MU can generate across all requests within a span of one minute.
  - The **duration of time** you commit.
    - The **longer** the commitment duration, the **more discounted** the hourly price becomes.
    - levels of commitment:
      - **No commitment**: **can delete** the Provisioned Throughput at any time.
      - **1 month**: **can't delete** the Provisioned Throughput until the one month commitment term is over.
      - **6 months**: **can't delete** the Provisioned Throughput until the six month commitment term is over.

- use:
  - `--model-id ${provisioned-model-arn}`

---

## Prompt caching

- `Prompt caching`
  - an optional feature that you can use with **supported models** on Amazon Bedrock to **reduce inference response latency** and **input token costs**.

- The cache has a `Time To Live (TTL)`, which resets with each successful cache hit.
  - many support 5-minute

- A cache entry is **stored on the server that processed the request**, and a later request can read it **only if that server handles** it before the entry expires.
- can be used in conjunction with `cross region inference`.

- Amazon Bedrock supports two types of prompt caching:
  - `Implicit Prompt Caching`
    - atomatically attempt to reuse eligible prompt prefixes.
      - **without** requiring cache controls in your request.
    - Keep **static content at the beginning** of your prompt and **dynamic content at the end** to increase the likelihood of an exact prefix match.
  - `Explicit Prompt Caching`.
    - control over which prompt content is eligible for caching.
    - Your request must include the cache controls supported by the model and API.
    - using `Cache checkpoints`: the markers that **define the contiguous subsection** of your prompt that you want to cache.

- **use case**:
  - can help when you have **workloads with long and repeated contexts** that are frequently reused for multiple queries.
    - e.g., if you have a chatbot where users can upload documents and ask questions about them, it can be time consuming for the model to process the document every time the user provides input. With prompt caching, you can **cache the document** so that future queries containing the document don't need to reprocess it.

- use with invokeModel

```json
"cachePoint": {
  "type": "default"
}
```

---

## Batch Inference

- can submit **multiple prompts** and generate responses **asynchronously**
- upload model **inputs** to S3
  - At least one JSONL file: `{ "recordId" : "string", "modelInput" : {JSON body} }`
- retrieve the **output** files from S3
  - `manifest.json.outs`: summary
  - JSONL file: `{ "recordId" : "string", "modelInput": {JSON body}, "modelOutput": {JSON body} }`
- recommend that you use a `virtual private cloud (VPC)`
  - to establish a private connection: a `VPC interface endpoint` with `AWS PrivateLink`

---

- API:
  - CreateModelInvocationJob
  - GetModelInvocationJob
  - ListModelInvocationJobs
  - StopModelInvocationJob

---

### Lab: simple batch inference

- Workflow: prepare JSONL -> upload to S3 -> create IAM role -> create job -> poll -> download output

### Set variables

```sh
export AWS_REGION=us-east-1
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export BUCKET=$(terraform -chdir=terraform/project output -raw project_bucket_name)
export ROLE_NAME=BedrockBatchLabRole
```

---

#### Upload the input to S3

```sh
aws s3 cp model/cap_perform/lab_batch/batch-input.jsonl s3://$BUCKET/input/batch-input.jsonl
# upload: model/cap_perform/lab_batch/batch-input.jsonl to s3://aws-bedrock-note-dev-us-east-1/input/batch-input.jsonl
```

#### Create the service role

- Bedrock assumes this role to **read** the input and **write** the output in S3.

```sh
cat > model/cap_perform/lab_batch/trust-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {"Service": "bedrock.amazonaws.com"},
    "Action": "sts:AssumeRole",
    "Condition": {
      "StringEquals": {"aws:SourceAccount": "${ACCOUNT_ID}"},
      "ArnEquals": {"aws:SourceArn": "arn:aws:bedrock:${AWS_REGION}:${ACCOUNT_ID}:model-invocation-job/*"}
    }
  }]
}
EOF

cat > model/cap_perform/lab_batch/s3-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Action": ["s3:GetObject", "s3:PutObject", "s3:ListBucket"],
    "Resource": ["arn:aws:s3:::${BUCKET}", "arn:aws:s3:::${BUCKET}/*"]
  }]
}
EOF

aws iam create-role \
  --role-name $ROLE_NAME \
  --assume-role-policy-document file://model/cap_perform/lab_batch/trust-policy.json

        # "RoleName": "BedrockBatchLabRole",
        # "RoleId": "AROAROFJQB4XGXLZ3TN6L",
        # "Arn": "arn:aws:iam::099139718958:role/BedrockBatchLabRole",

aws iam put-role-policy \
  --role-name $ROLE_NAME \
  --policy-name BatchS3Access \
  --policy-document file://model/cap_perform/lab_batch/s3-policy.json

export ROLE_ARN=arn:aws:iam::${ACCOUNT_ID}:role/${ROLE_NAME}
```

#### Create the batch job

```sh
aws bedrock create-model-invocation-job \
  --region $AWS_REGION \
  --job-name linux-qa-batch-001 \
  --role-arn $ROLE_ARN \
  --model-id amazon.nova-lite-v1:0 \
  --input-data-config "s3InputDataConfig={s3Uri=s3://$BUCKET/input/batch-input.jsonl}" \
  --output-data-config "s3OutputDataConfig={s3Uri=s3://$BUCKET/output/}"

# {
#     "jobArn": "arn:aws:bedrock:us-east-1:099139718958:model-invocation-job/gbowj719u6r1"
# }

export JOB_ARN=arn:aws:bedrock:us-east-1:099139718958:model-invocation-job/gbowj719u6r1
```

#### Monitor the job

- Status: `Submitted` -> `Validating` -> `Scheduled` -> `InProgress` -> `Completed` (or `Failed` / `Stopped`)

```sh
aws bedrock get-model-invocation-job \
  --region $AWS_REGION \
  --job-identifier $JOB_ARN \
  --query '{status:status,message:message}'

# {
#     "status": "Submitted",
#     "message": null
# }

aws bedrock list-model-invocation-jobs --region $AWS_REGION \
  --query 'invocationJobSummaries[].{name:jobName,status:status}'

# [
#     {
#         "name": "linux-qa-batch-001",
#         "status": "Completed"
#     }
# ]
```

![batch_inference](./img/batch_inference.png)

---

#### Retrieve the output

````sh
aws s3 ls s3://$BUCKET/output/ --recursive
# 2026-12-16 20:12:58          0 output/gbowj719u6r1/
# 2026-12-16 20:15:41     160202 output/gbowj719u6r1/batch-input.jsonl.out
# 2026-12-16 20:15:41        485 output/gbowj719u6r1/manifest.json.out

# download
JOB_ID=${JOB_ARN##*/}
aws s3 cp s3://$BUCKET/output/$JOB_ID/ model/cap_perform/lab_batch/ --recursive
# download: s3://aws-bedrock-note-dev-us-east-1/output/gbowj719u6r1/manifest.json.out to model/cap_perform/lab_batch/manifest.json.out
# download: s3://aws-bedrock-note-dev-us-east-1/output/gbowj719u6r1/batch-input.jsonl.out to model/cap_perform/lab_batch/batch-input.jsonl.out

# summary: counts and token totals
cat model/cap_perform/lab_batch/manifest.json.out
# {"totalRecordCount":100,"processedRecordCount":100,"successRecordCount":100,"errorRecordCount":0,"inputTokenCount":1480,"outputTokenCount":29847,"cacheReadInputTokenCount":0,"cacheWriteInputTokenCount":0,"cacheWrite1hInputTokenCount":0,"inputAudioSecond":0,"inputVideoSecond":0,"inputStandardImageCount":0,"inputDocumentImageCount":0,"inputTextTokenCount":0,"inputImageTokenCount":0,"inputAudioTokenCount":0,"inputVideoTokenCount":0,"outputTextTokenCount":0,"outputImageTokenCount":0}

# output records: recordId, modelInput, modelOutput
head -n 1 model/cap_perform/lab_batch/batch-input.jsonl.out | jq '.modelOutput.output.message.content[0].text'
# "A subnet mask and CIDR (Classless Inter-Domain Routing) notation are both used to define the network and host portions of an IP address. They help in determining which part of the IP address represents the network and which part represents the host.\n\n### Subnet Mask\n\nA subnet mask is a 32-bit number that masks an IP address and divides the IP address into network and host components. It is used in conjunction with an IP address to determine the subnet to which the IP address belongs.\n\nFor example, consider an IP address of `192.168.1.100` and a subnet mask of `255.255.255.0`.\n\n- **IP Address:** `192.168.1.100`\n- **Subnet Mask:** `255.255.255.0`\n\nIn binary, the subnet mask `255.255.255.0` looks like this:\n\n```\n11111111.11111111.11111111.00000000\n```\n\nThe `1`s in the subnet mask indicate the network portion of the IP address, while the `0`s indicate the host portion. So, in this case, the network portion is `192"
````

#### Clean up

```sh
aws iam delete-role-policy --role-name $ROLE_NAME --policy-name BatchS3Access
aws iam delete-role --role-name $ROLE_NAME
```

- Notes
  - Output order is **not guaranteed**: match results by `recordId`.
  - Failed records contain an `error` field instead of `modelOutput`.
  - Use `aws bedrock stop-model-invocation-job --job-identifier $JOB_ARN` to cancel.

---

## Inference profiles

- `Inference profiles`
  - a resource in Amazon Bedrock that **define a model** and one or more **Regions** to which the inference profile can route model invocation requests.
  - used to:
    - Track usage metrics
    - Use tags to monitor costs
    - Cross-Region inference

- types of inference profiles
  - **Cross Region (system-defined) inference profiles**:
    - predefined in Amazon Bedrock and **include multiple Regions** to which requests for a model can be routed.
  - **Application inference profiles**
    - a **user** creates to **track costs and model usage**.
    - You can create an `inference profile` that routes model invocation requests to one Region or to multiple Regions:
      - one Region
      - across multiple Regions

- additionally used to:
  - Model inference
  - Knowledge base vector embedding and response generation
  - Model evaluation
  - Prompt management
  - Flows

- API:
  - CreateInferenceProfile
  - GetInferenceProfile
  - DeleteInferenceProfile
  - ListInferenceProfiles

---

### Lab: Create an application inference profile

- use aws cli
- model amazon.nova-lite-v1:0
- invoke with cli
- inference profile
  - create
  - list
  - get
  - delete

#### Set variables

```sh
export AWS_REGION=us-east-1
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export PROFILE_NAME=lab-nova-lite-profile
```

#### Create

- `copyFrom` is the source of the profile:
  - **single Region**: the foundation model ARN (used here)
  - **multi-Region**: the ARN of a cross-Region (system-defined) profile, such as `arn:aws:bedrock:us-east-1:${ACCOUNT_ID}:inference-profile/us.amazon.nova-lite-v1:0`
- Tags are used to track cost and usage.

```sh
aws bedrock create-inference-profile \
  --region $AWS_REGION \
  --inference-profile-name $PROFILE_NAME \
  --description "Lab: application inference profile for Nova Lite" \
  --model-source copyFrom=arn:aws:bedrock:${AWS_REGION}::foundation-model/amazon.nova-lite-v1:0 \
  --tags key=project,value=bedrock-lab key=env,value=dev

# {
#     "inferenceProfileArn": "arn:aws:bedrock:us-east-1:099139718958:application-inference-profile/z1lufdb22f7j",
#     "status": "ACTIVE"
# }

export PROFILE_ARN=arn:aws:bedrock:us-east-1:099139718958:application-inference-profile/z1lufdb22f7j
```

#### List

- `--type-equals APPLICATION` shows only the profiles you created.

```sh
aws bedrock list-inference-profiles \
  --region $AWS_REGION \
  --type-equals APPLICATION \
  --query 'inferenceProfileSummaries[].{name:inferenceProfileName,type:type,status:status,arn:inferenceProfileArn}'
```

#### Get

```sh
aws bedrock get-inference-profile \
  --region $AWS_REGION \
  --inference-profile-identifier $PROFILE_ARN
```

### Invoke with the profile

- Use the **profile ARN** as the `--model-id`.

```sh
aws bedrock-runtime invoke-model \
  --region $AWS_REGION \
  --model-id $PROFILE_ARN \
  --content-type application/json \
  --accept application/json \
  --cli-binary-format raw-in-base64-out \
  --body '{
    "messages": [
      {
        "role": "user",
        "content": [{"text": "What is an inference profile in Amazon Bedrock? Answer in two sentences."}]
      }
    ],
    "inferenceConfig": {
      "maxTokens": 200,
      "temperature": 0.3
    }
  }' \
  model/cap_perform/lab_profile/response.json

cat model/cap_perform/lab_profile/response.json
# {"output":{"message":{"content":[{"text":"An inference profile in Amazon Bedrock is a configuration that specifies the compute resources allocated for model inference, including the type and number of instances, to optimize performance and cost. It allows users to tailor their model deployment to specific workload requirements."}],"role":"assistant"}},"stopReason":"end_turn","usage":{"inputTokens":15,"outputTokens":48,"totalTokens":63,"cacheReadInputTokenCount":0,"cacheWriteInputTokenCount":0}}
```

![inference_profile01](./img/inference_profile01.png)

![inference_profile02](./img/inference_profile02.png)

- Check usage in `CloudWatch`: namespace `AWS/Bedrock`, dimension `ModelId` = the profile ARN (metrics can take a few minutes to appear).

![inference_profile_cloudwatch](./img/inference_profile_cloudwatch.png)

#### Delete

```sh
aws bedrock delete-inference-profile \
  --region $AWS_REGION \
  --inference-profile-identifier $PROFILE_ARN
```

---

## Cross-region Inference

- can choose a `cross-Region inference profile` tied to a **specific geography** (such as US or EU), or a **global inference profile**.
  - There's **no additional routing cost** for using cross-Region inference.
  - **not** required **manual** Region enablement
- **specific geography**:
  - selects a commercial AWS **Region within that geography** to process your inference request.
- **global inference profiles**
  - automatically selects a commercial AWS Region to process the request.
- choose based on:
  - Data residency
  - Request routing
  - Choose Global for cost optimization

---

### SCPs

- if SCPs block unused Regions, must
  - either **allow access to all destination** Regions listed in the Geographic cross-Region inference profile for your source Region
  - or add an **inference-profile exception** as described in the following note.

---
