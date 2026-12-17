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
  - [Lab: Simple invoke with On-Demand flex capacity](#lab-simple-invoke-with-on-demand-flex-capacity)
    - [with cli](#with-cli)
    - [with boto3](#with-boto3)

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

## Lab: Simple invoke with On-Demand flex capacity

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
    modelId=MODEL_ID,
    contentType="application/json",
    accept="application/json",
    body=json.dumps({
        "service_tier": "flex",
    }),
)
```

```sh
python3 model/cap_perform/lab_flex/invoke_flex.py
```
