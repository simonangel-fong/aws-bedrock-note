# Bedrock Capacity

[Back](../README.md)

- [Bedrock Capacity](#bedrock-capacity)
  - [Capacity](#capacity)
    - [capacity options](#capacity-options)
      - [On-Demand: Standard](#on-demand-standard)
      - [On-Demand: Flex](#on-demand-flex)
      - [On-Demand: Priority](#on-demand-priority)
      - [Reserved Tier](#reserved-tier)
      - [Batch](#batch)
      - [Cross-Region Inference](#cross-region-inference)
    - [Limits \& Quotas](#limits--quotas)
    - [Optimization Strategies](#optimization-strategies)
  - [Lab: invoke with On-Demand flex capacity](#lab-invoke-with-on-demand-flex-capacity)
    - [with cli](#with-cli)
    - [with boto3](#with-boto3)
  - [batch inference](#batch-inference)
  - [Lab: simple batch inference](#lab-simple-batch-inference)
    - [Set variables](#set-variables)
    - [Upload the input to S3](#upload-the-input-to-s3)
    - [Create the service role](#create-the-service-role)
    - [Create the batch job](#create-the-batch-job)
    - [Monitor the job](#monitor-the-job)
    - [Retrieve the output](#retrieve-the-output)
    - [Clean up](#clean-up)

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

## Lab: invoke with On-Demand flex capacity

### with cli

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

### with boto3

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

## batch inference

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

## Lab: simple batch inference

- Workflow: prepare JSONL -> upload to S3 -> create IAM role -> create job -> poll -> download output

### Set variables

```sh
export AWS_REGION=us-east-1
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export BUCKET=$(terraform -chdir=terraform/project output -raw project_bucket_name)
export ROLE_NAME=BedrockBatchLabRole
```

---

### Upload the input to S3

```sh
aws s3 mb s3://$BUCKET --region $AWS_REGION

aws s3 cp model/cap_perform/lab_batch/batch-input.jsonl s3://$BUCKET/input/batch-input.jsonl
```

### Create the service role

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

cat > model/cap_perform/lab_batch//s3-policy.json <<EOF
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
  --assume-role-policy-document file://$WORKDIR/trust-policy.json

aws iam put-role-policy \
  --role-name $ROLE_NAME \
  --policy-name BatchS3Access \
  --policy-document file://$WORKDIR/s3-policy.json

export ROLE_ARN=arn:aws:iam::${ACCOUNT_ID}:role/${ROLE_NAME}
```

### Create the batch job

```sh
aws bedrock create-model-invocation-job \
  --region $AWS_REGION \
  --job-name linux-qa-batch-001 \
  --role-arn $ROLE_ARN \
  --model-id amazon.nova-lite-v1:0 \
  --input-data-config "s3InputDataConfig={s3Uri=s3://$BUCKET/input/batch-input.jsonl}" \
  --output-data-config "s3OutputDataConfig={s3Uri=s3://$BUCKET/output/}"
# {"jobArn": "arn:aws:bedrock:us-east-1:123456789012:model-invocation-job/xxxxxxxx"}

export JOB_ARN=<jobArn>
```

### Monitor the job

- Status: `Submitted` -> `Validating` -> `Scheduled` -> `InProgress` -> `Completed` (or `Failed` / `Stopped`)

```sh
aws bedrock get-model-invocation-job \
  --region $AWS_REGION \
  --job-identifier $JOB_ARN \
  --query '{status:status,message:message}'

aws bedrock list-model-invocation-jobs --region $AWS_REGION \
  --query 'invocationJobSummaries[].{name:jobName,status:status}'
```

### Retrieve the output

```sh
aws s3 ls s3://$BUCKET/output/ --recursive

JOB_ID=${JOB_ARN##*/}
aws s3 cp s3://$BUCKET/output/$JOB_ID/ $WORKDIR/output/ --recursive

# summary: counts and token totals
cat $WORKDIR/output/manifest.json.out

# output records: recordId, modelInput, modelOutput
head -n 1 $WORKDIR/output/batch-input.jsonl.out | jq '.modelOutput.output.message.content[0].text'
```

### Clean up

```sh
aws s3 rb s3://$BUCKET --force
aws iam delete-role-policy --role-name $ROLE_NAME --policy-name BatchS3Access
aws iam delete-role --role-name $ROLE_NAME
```

- Notes
  - Output order is **not guaranteed**: match results by `recordId`.
  - Failed records contain an `error` field instead of `modelOutput`.
  - Use `aws bedrock stop-model-invocation-job --job-identifier $JOB_ARN` to cancel.
