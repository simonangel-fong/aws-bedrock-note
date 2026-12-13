# Bedrock Evaluation

[Back](../README.md)

- [Bedrock Evaluation](#bedrock-evaluation)
  - [Model Evaluation](#model-evaluation)
    - [Evaluation Task Types](#evaluation-task-types)
    - [Prompt Dataset](#prompt-dataset)
  - [Lab: Automatic Model](#lab-automatic-model)
    - [1. Variables](#1-variables)
    - [2. S3 bucket for results](#2-s3-bucket-for-results)
    - [3. IAM service role](#3-iam-service-role)
    - [4. Create the evaluation job](#4-create-the-evaluation-job)
    - [5. Check status and get results](#5-check-status-and-get-results)
    - [6. Clean up](#6-clean-up)
    - [Notes](#notes)
  - [Lab: LLM as a judge](#lab-llm-as-a-judge)

---

## Model Evaluation

### Evaluation Task Types

- `evaluation task type`
  - a task you want the model to perform based on information in your prompts.
  - can choose **one task type** per model evaluation job.

- details dataset and metrics: https://docs.aws.amazon.com/bedrock/latest/userguide/model-evaluation-tasks.html

- use cases

| Task type               | Application type                                                                             |
| ----------------------- | -------------------------------------------------------------------------------------------- |
| General text generation | chatbots                                                                                     |
| Text summarization      | summaries of news, legal documents, academic papers, content previews, and content curation. |
| Question and answer     | generating automatic help-desk responses, information retrieval, and e-learning.             |
| Text classification     | categorize text into pre-defined categories.                                                 |

---

### Prompt Dataset

- Must specify during inference
- can use
  - built-in datasets
  - bring your own prompt datasets

---

## Lab: Automatic Model

- Goal: evaluate `DeepSeek-R1` with the **AWS CLI**, using a **built-in dataset** (`Builtin.BoolQ`, question & answer task).
- No need to upload a dataset to S3; S3 is only used for the **results**.

### 1. Variables

```sh
export AWS_REGION=us-east-1
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export BUCKET=bedrock-eval-${ACCOUNT_ID}-${AWS_REGION}
export ROLE_NAME=BedrockEvalRole
export MODEL_ID=us.deepseek.r1-v1:0   # inference profile; R1 has no on-demand direct ID

# confirm the model is available
aws bedrock list-foundation-models --by-provider deepseek --query "modelSummaries[].[modelId,inferenceTypesSupported[0]]" --output text
# deepseek.v3.2   ON_DEMAND
# deepseek.r1-v1:0        INFERENCE_PROFILE
```

### 2. S3 bucket for results

```sh
aws s3 mb s3://$BUCKET --region $AWS_REGION
```

### 3. IAM service role

- Bedrock assumes this role to **invoke the model** and **write results** to S3.

```sh
cat > trust.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "Service": "bedrock.amazonaws.com" },
    "Action": "sts:AssumeRole",
    "Condition": {
      "StringEquals": { "aws:SourceAccount": "$ACCOUNT_ID" },
      "ArnLike": { "aws:SourceArn": "arn:aws:bedrock:$AWS_REGION:$ACCOUNT_ID:evaluation-job/*" }
    }
  }]
}
EOF

cat > policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream", "bedrock:GetInferenceProfile"],
      "Resource": [
        "arn:aws:bedrock:*::foundation-model/deepseek.r1-v1:0",
        "arn:aws:bedrock:*:$ACCOUNT_ID:inference-profile/us.deepseek.r1-v1:0"
      ]
    },
    {
      "Effect": "Allow",
      "Action": ["s3:PutObject", "s3:GetObject", "s3:ListBucket"],
      "Resource": ["arn:aws:s3:::$BUCKET", "arn:aws:s3:::$BUCKET/*"]
    }
  ]
}
EOF

aws iam create-role --role-name $ROLE_NAME --assume-role-policy-document file://trust.json
aws iam put-role-policy --role-name $ROLE_NAME --policy-name BedrockEvalAccess --policy-document file://policy.json
export ROLE_ARN=arn:aws:iam::$ACCOUNT_ID:role/$ROLE_NAME
```

### 4. Create the evaluation job

- `taskType`: `QuestionAndAnswer`
- `dataset.name`: `Builtin.BoolQ` (built-in; **no** `datasetLocation`)
- `metricNames`: `Builtin.Accuracy`

```sh
cat > eval-config.json <<'EOF'
{
  "automated": {
    "datasetMetricConfigs": [
      {
        "taskType": "QuestionAndAnswer",
        "dataset": { "name": "Builtin.BoolQ" },
        "metricNames": ["Builtin.Accuracy"]
      }
    ]
  }
}
EOF

cat > inference-config.json <<EOF
{
  "models": [
    {
      "bedrockModel": {
        "modelIdentifier": "$MODEL_ID",
        "inferenceParams": "{\"inferenceConfig\":{\"maxTokens\":512,\"temperature\":0}}"
      }
    }
  ]
}
EOF

aws bedrock create-evaluation-job \
  --job-name deepseek-r1-boolq-eval \
  --role-arn $ROLE_ARN \
  --evaluation-config file://eval-config.json \
  --inference-config file://inference-config.json \
  --output-data-config s3Uri=s3://$BUCKET/results/ \
  --region $AWS_REGION
# { "jobArn": "arn:aws:bedrock:us-east-1:<account>:evaluation-job/xxxxxxxx" }
```

### 5. Check status and get results

```sh
export JOB_ARN=<jobArn from above>

aws bedrock get-evaluation-job --job-identifier $JOB_ARN \
  --query "[status,failureMessages]" --output json
# InProgress -> Completed (may take several minutes)

aws bedrock list-evaluation-jobs --query "jobSummaries[].[jobName,status]" --output table

# results
aws s3 ls s3://$BUCKET/results/ --recursive
aws s3 cp s3://$BUCKET/results/ ./eval-results --recursive
```

- Output: a JSONL file per model/dataset, with each prompt, model response, and the accuracy score.

### 6. Clean up

```sh
aws bedrock stop-evaluation-job --job-identifier $JOB_ARN   # only if still running
aws s3 rb s3://$BUCKET --force
aws iam delete-role-policy --role-name $ROLE_NAME --policy-name BedrockEvalAccess
aws iam delete-role --role-name $ROLE_NAME
```

### Notes

- Built-in dataset names: `Builtin.BoolQ`, `Builtin.NaturalQuestions`, `Builtin.TriviaQA` (Q&A); `Builtin.Gigaword` (summarization); `Builtin.Bold`, `Builtin.RealToxicityPrompts`, `Builtin.T-Rex` (generation); `Builtin.WomensEcommerceClothingReviews` (classification).
- Metrics for automatic jobs: `Builtin.Accuracy`, `Builtin.Robustness`, `Builtin.Toxicity`.
- Built-in datasets are **small** (about 100 prompts each), so the job stays cheap and quick.
- If `create-evaluation-job` rejects the model, check the supported models for model evaluation in the console (Bedrock > Evaluations) or the docs; support varies by model and region.

---

## Lab: LLM as a judge
