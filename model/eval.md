# Bedrock Evaluation

[Back](../README.md)

- [Bedrock Evaluation](#bedrock-evaluation)
  - [Model Evaluation](#model-evaluation)
    - [Evaluation Task Types](#evaluation-task-types)
    - [Prompt Dataset](#prompt-dataset)
  - [Lab: Automatic Model](#lab-automatic-model)
    - [1. Deploy the project resources (once)](#1-deploy-the-project-resources-once)
    - [2. Variables](#2-variables)
    - [3. Create the evaluation job](#3-create-the-evaluation-job)
    - [4. Check status and get results](#4-check-status-and-get-results)
    - [5. Clean up](#5-clean-up)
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

- What is managed where

| Resource                | Managed by            | Why                                                                                 |
| ----------------------- | --------------------- | ----------------------------------------------------------------------------------- |
| S3 bucket (results)     | **Terraform**         | long-lived, shared by all labs (`terraform/project/05_s3.tf`)                       |
| IAM service role (eval) | **Terraform**         | long-lived, shared; least-privilege policy (`terraform/project/06_iam_eval.tf`)     |
| Evaluation job          | **AWS CLI** (per run) | one-shot and immutable: name must be unique, cannot be updated, costs money per run |

- The job could also be written as `aws_bedrock_evaluation_job`, but then any change **replaces** (re-runs) the job and `terraform destroy` has to deal with finished jobs. Keep it in the CLI.

### 1. Deploy the project resources (once)

```sh
terraform -chdir=terraform/project init -backend-config=backend.tfvars
terraform -chdir=terraform/project apply
```

### 2. Variables

```sh
export AWS_REGION=us-east-1
export BUCKET=$(terraform -chdir=terraform/project output -raw project_bucket_name)
export ROLE_ARN=$(terraform -chdir=terraform/project output -raw eval_role_arn)
export MODEL_ID=us.deepseek.v3.2

# confirm the model is available
aws bedrock list-foundation-models --region $AWS_REGION   \
  --by-provider deepseek  \
  --query "modelSummaries[].[modelId,inferenceTypesSupported[0]]"   \
  --output text
```

### 3. Create the evaluation job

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

# job names must be unique: add a timestamp for re-runs
export JOB_NAME=deepseek-r1-boolq-$(date +%Y%m%d-%H%M%S)

export JOB_ARN=$(aws bedrock create-evaluation-job \
  --job-name $JOB_NAME \
  --role-arn $ROLE_ARN \
  --evaluation-config file://eval-config.json \
  --inference-config file://inference-config.json \
  --output-data-config s3Uri=s3://$BUCKET/eval-results/ \
  --region $AWS_REGION \
  --query jobArn --output text)

echo $JOB_ARN
# arn:aws:bedrock:us-east-1:<account>:evaluation-job/xxxxxxxx
```

### 4. Check status and get results

```sh
aws bedrock get-evaluation-job --job-identifier $JOB_ARN --region $AWS_REGION \
  --query "[status,failureMessages]" --output json
# InProgress -> Completed (may take several minutes)

aws bedrock list-evaluation-jobs --region $AWS_REGION \
  --query "jobSummaries[].[jobName,status]" --output table

# results
aws s3 ls s3://$BUCKET/eval-results/ --recursive
aws s3 cp s3://$BUCKET/eval-results/ ./eval-results --recursive
```

- Output: a JSONL file per model/dataset, with each prompt, model response, and the accuracy score.

### 5. Clean up

```sh
# only if the job is still running
aws bedrock stop-evaluation-job --job-identifier $JOB_ARN --region $AWS_REGION

# results only (keep the project bucket and role for the next lab)
aws s3 rm s3://$BUCKET/eval-results/ --recursive

# everything (bucket has force_destroy = true)
terraform -chdir=terraform/project destroy
```

### Notes

- Built-in dataset names: `Builtin.BoolQ`, `Builtin.NaturalQuestions`, `Builtin.TriviaQA` (Q&A); `Builtin.Gigaword` (summarization); `Builtin.Bold`, `Builtin.RealToxicityPrompts`, `Builtin.T-Rex` (generation); `Builtin.WomensEcommerceClothingReviews` (classification).
- Metrics for automatic jobs: `Builtin.Accuracy`, `Builtin.Robustness`, `Builtin.Toxicity`.
- Built-in datasets are **small** (about 100 prompts each), so the job stays cheap and quick.
- The role's trust policy is limited to **evaluation jobs in this account and Region**; its permissions are limited to **DeepSeek models** and the **project bucket**. To evaluate another provider's model, extend `eval_access` in `06_iam_eval.tf`.
- If `create-evaluation-job` rejects the model, check the supported models for model evaluation in the console (Bedrock > Evaluations) or the docs; support varies by model and region.

---

## Lab: LLM as a judge
