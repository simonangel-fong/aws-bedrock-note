# Bedrock Evaluation: Model

[Back](../../README.md)

- [Bedrock Evaluation: Model](#bedrock-evaluation-model)
  - [Model Evaluation](#model-evaluation)
    - [Evaluation Task Types](#evaluation-task-types)
    - [Prompt Dataset](#prompt-dataset)
  - [Lab: Automatic Model](#lab-automatic-model)
    - [Variables and Model](#variables-and-model)
    - [Create Job](#create-job)
    - [List Jobs](#list-jobs)
    - [Check out result](#check-out-result)
    - [Clear up](#clear-up)
  - [Lab: LLM as a judge](#lab-llm-as-a-judge)
    - [Variables and Dataset](#variables-and-dataset)
    - [Create Job](#create-job-1)
    - [List Jobs](#list-jobs-1)
    - [Check out result](#check-out-result-1)
    - [Clear up](#clear-up-1)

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

- example: custom prompt dataset

```json
{
  "prompt":"The prompt you used to generate the model response",
  "referenceResponse":"(Optional) a ground truth response",
  "category":"(Optional) a category for the prompt",
  "modelResponses":[
    {
      "response":"The response your model generated",
      "modelIdentifier":"A string identifying your model"
    }
  ]
}
{"prompt":"The prompt you used to generate the model response","referenceResponse":"(Optional) a ground truth response","category":"(Optional) a category for the prompt","modelResponses":[{"response":"The response your model generated","modelIdentifier":"A string identifying your model"}]}
{"prompt":"The prompt you used to generate the model response","referenceResponse":"(Optional) a ground truth response","category":"(Optional) a category for the prompt","modelResponses":[{"response":"The response your model generated","modelIdentifier":"A string identifying your model"}]}
{"prompt":"The prompt you used to generate the model response","referenceResponse":"(Optional) a ground truth response","category":"(Optional) a category for the prompt","modelResponses":[{"response":"The response your model generated","modelIdentifier":"A string identifying your model"}]}
{"prompt":"The prompt you used to generate the model response","referenceResponse":"(Optional) a ground truth response","category":"(Optional) a category for the prompt","modelResponses":[{"response":"The response your model generated","modelIdentifier":"A string identifying your model"}]}
{"prompt":"The prompt you used to generate the model response","referenceResponse":"(Optional) a ground truth response","category":"(Optional) a category for the prompt","modelResponses":[{"response":"The response your model generated","modelIdentifier":"A string identifying your model"}]}
```

---

## Lab: Automatic Model

- Goal: evaluate `DeepSeek V3.2` (`deepseek.v3.2`) with the **AWS CLI**, using a **built-in dataset** (`Builtin.BoolQ`, question & answer task).
- used s3 bucket and IAM role managed by Terraform

---

### Variables and Model

```sh
export AWS_REGION=us-east-1
export BUCKET=$(terraform -chdir=terraform/project output -raw project_bucket_name)
export ROLE_ARN=$(terraform -chdir=terraform/project output -raw eval_role_arn)


# confirm the model is available
aws bedrock list-foundation-models \
  --region $AWS_REGION \
  --query "modelSummaries[].{modelId:modelId,modelArn:modelArn}" \
  --output table | grep -i "deepseek"

# |  arn:aws:bedrock:us-east-1::foundation-model/deepseek.v3.2                                 |  deepseek.v3.2                                  |
# |  arn:aws:bedrock:us-east-1::foundation-model/deepseek.r1-v1:0                              |  deepseek.r1-v1:0                               |

export MODEL_ID=deepseek.v3.2
export MODEL_ARN=arn:aws:bedrock:$AWS_REGION::foundation-model/$MODEL_ID
```

---

### Create Job

```sh
export JOB_NAME=${MODEL_ID//./-}-boolq-$(date +%Y%m%d-%H%M%S)   # job names must be unique: [a-z0-9-] only, so deepseek.v3.2 -> deepseek-v3-2

# create evaluation configuration
cat > evaluation/model/lab_automatic/eval-config.json <<'EOF'
{
  "automated": {
    "datasetMetricConfigs": [
      {
        "taskType": "QuestionAndAnswer",
        "dataset": { "name": "Builtin.BoolQ" },
        "metricNames": ["Builtin.Accuracy", "Builtin.Robustness"]
      }
    ]
  }
}
EOF

# create inference configuration
cat > evaluation/model/lab_automatic/eval-inference-config.json <<EOF
{
  "models": [
    {
      "bedrockModel": {
        "modelIdentifier": "$MODEL_ARN",
        "inferenceParams": "{\"inferenceConfig\":{\"maxTokens\":512,\"temperature\":0.7,\"topP\":0.9}}"
      }
    }
  ]
}
EOF

# create eval job
export JOB_ARN=$(aws bedrock create-evaluation-job  \
  --region $AWS_REGION  \
  --job-name $JOB_NAME  \
  --role-arn $ROLE_ARN  \
  --evaluation-config file://evaluation/model/lab_automatic/eval-config.json       \
  --inference-config file://evaluation/model/lab_automatic/eval-inference-config.json   \
  --output-data-config s3Uri=s3://$BUCKET/evaluation/model  \
  --query jobArn --output text)

echo $JOB_ARN
# arn:aws:bedrock:us-east-1:099139718958:evaluation-job/dvg5aqjc8pwo
```

---

### List Jobs

```sh
# list jobs
aws bedrock list-evaluation-jobs --max-items 5 \
  --sort-by CreationTime --sort-order Descending \
  --query "jobSummaries[].{Name:jobName,Status:status,Model:modelIdentifiers[0],Created:creationTime}" \
  --output table

# --------------------------------------------------------------------------
# |                           ListEvaluationJobs                           |
# +---------+--------------------------------------------------------------+
# |  Created|  2026-12-14T02:35:38.060430+00:00                            |
# |  Model  |  arn:aws:bedrock:us-east-1::foundation-model/deepseek.v3.2   |
# |  Name   |  deepseek-v3-2-boolq-20261213-212652                         |
# |  Status |  InProgress                                                  |
# +---------+--------------------------------------------------------------+

# status of one job, with the failure reason if any
aws bedrock get-evaluation-job --region $AWS_REGION   \
--job-identifier $JOB_ARN \
--query "{status:status,fail:failureMessages}"
```

---

### Check out result

```sh
# list results
aws s3 ls s3://$BUCKET/evaluation/model/ --recursive
# download
aws s3 cp s3://$BUCKET/evaluation/model/ ./eval-results --recursive
```

![eval_model_ds](./img/eval_model_ds.png)

---

### Clear up

```sh
# stop on-going job
aws bedrock stop-evaluation-job --region $AWS_REGION --job-identifier $JOB_ARN

# delete jobs
aws bedrock batch-delete-evaluation-job --region $AWS_REGION --job-identifiers $JOB_ARN

# remove result
aws s3 rm s3://$BUCKET/evaluation/model/ --recursive
```

---

## Lab: LLM as a judge

- Goal: use a **judge model** to score the answers of a **generator model** with the **AWS CLI**, using a **custom prompt dataset**.
- test cases: linux-qa.jsonl
  - 50 common DevOps engineer interview questions about Linux
  - 5 categories x 10: `processes`, `filesystem`, `networking`, `systemd`, `troubleshooting`
  - each line has `prompt`, `referenceResponse` (ground truth) and `category`
- generator model: `deepseek.v3.2`
- judge model: `anthropic.claude-haiku-4-5-20251001-v1:0` via the `us.` cross-region inference profile
  - should be a **different** model than the generator, to avoid self-preference bias
  - `claude-sonnet-4-6` failed with `You don't have access to the specified evaluator model`: a direct `converse` call showed the IAM user lacks `aws-marketplace:Subscribe` / `ViewSubscriptions`, which Anthropic models need for the first-time subscription.
  - always test the judge first with a direct call (see below) before creating the job.
- the existing Terraform role needs no change: it already allows `bedrock:InvokeModel` on foundation models and inference profiles, and `s3` access on the project bucket.

---

### Variables and Dataset

```sh
export AWS_REGION=us-east-1
export BUCKET=$(terraform -chdir=terraform/project output -raw project_bucket_name)
export ROLE_ARN=$(terraform -chdir=terraform/project output -raw eval_role_arn)

# generator
export MODEL_ID=deepseek.v3.2
export MODEL_ARN=arn:aws:bedrock:$AWS_REGION::foundation-model/$MODEL_ID

# judge: check that the profile exists
aws bedrock list-inference-profiles --region $AWS_REGION \
  --query "inferenceProfileSummaries[?contains(inferenceProfileId,'claude-haiku-4-5')].inferenceProfileId" \
  --output text

# global.anthropic.claude-haiku-4-5-20251001-v1:0 us.anthropic.claude-haiku-4-5-20251001-v1:0

export JUDGE_ID=us.anthropic.claude-haiku-4-5-20251001-v1:0

# confirm the CALLER has access to the judge (same access check the job does)
aws bedrock-runtime converse --region $AWS_REGION --model-id $JUDGE_ID \
  --messages '[{"role":"user","content":[{"text":"hi"}]}]' \
  --inference-config '{"maxTokens":10}' \
  --query 'output.message.content[0].text' --output text

# smoke test first: only the first 5 questions
head -n 5 evaluation/model/linux-qa.jsonl > evaluation/model/lab_llm_as_judge/linux-qa-5.jsonl

# upload dataset
aws s3 cp evaluation/model/lab_llm_as_judge/linux-qa-5.jsonl s3://$BUCKET/evaluation/datasets/linux-qa-5.jsonl
# upload: evaluation/model/lab_llm_as_judge/linux-qa-5.jsonl to s3://aws-bedrock-note-dev-us-east-1/evaluation/datasets/linux-qa-5.jsonl

aws s3 cp evaluation/model/lab_llm_as_judge/linux-qa.jsonl   s3://$BUCKET/evaluation/datasets/linux-qa.jsonl
# upload: evaluation/model/lab_llm_as_judge/linux-qa.jsonl to s3://aws-bedrock-note-dev-us-east-1/evaluation/datasets/linux-qa.jsonl
```

---

### Create Job

- a judge job has more nested settings, so use a single `--cli-input-json` file.
- `applicationType` must be `ModelEvaluation`.
- `taskType` is `General` for a custom dataset.
- `evaluatorModelConfig` = the judge. `inferenceConfig` = the generator.

```sh
export DATASET=linux-qa   # switch to linux-qa for the full 50
export JOB_NAME=${MODEL_ID//./-}-judge-$(date +%Y%m%d-%H%M%S)

cat > evaluation/model/judge-job.json <<EOF
{
  "jobName": "$JOB_NAME",
  "applicationType": "ModelEvaluation",
  "roleArn": "$ROLE_ARN",
  "evaluationConfig": {
    "automated": {
      "datasetMetricConfigs": [
        {
          "taskType": "General",
          "dataset": {
            "name": "$DATASET",
            "datasetLocation": { "s3Uri": "s3://$BUCKET/evaluation/datasets/$DATASET.jsonl" }
          },
          "metricNames": [
            "Builtin.Correctness",
            "Builtin.Completeness",
            "Builtin.Helpfulness"
          ]
        }
      ],
      "evaluatorModelConfig": {
        "bedrockEvaluatorModels": [
          { "modelIdentifier": "$JUDGE_ID" }
        ]
      }
    }
  },
  "inferenceConfig": {
    "models": [
      {
        "bedrockModel": {
          "modelIdentifier": "$MODEL_ARN",
          "inferenceParams": "{\"inferenceConfig\":{\"maxTokens\":512,\"temperature\":0.7,\"topP\":0.9}}"
        }
      }
    ]
  },
  "outputDataConfig": {
    "s3Uri": "s3://$BUCKET/evaluation/judge/"
  }
}
EOF

export JOB_ARN=$(aws bedrock create-evaluation-job \
  --region $AWS_REGION \
  --cli-input-json file://evaluation/model/lab_llm_as_judge/judge-job.json \
  --query jobArn --output text)

echo $JOB_ARN
# arn:aws:bedrock:us-east-1:099139718958:evaluation-job/9t9jvw3n7jm5
```

- metrics used (reference-based): `Builtin.Correctness`, `Builtin.Completeness` use `referenceResponse`.
- other available judge metrics: `Builtin.Faithfulness`, `Builtin.Coherence`, `Builtin.Relevance`, `Builtin.FollowingInstructions`, `Builtin.ProfessionalStyleAndTone`, `Builtin.Harmfulness`, `Builtin.Stereotyping`, `Builtin.Refusal`.

---

### List Jobs

```sh
aws bedrock list-evaluation-jobs --max-items 5 \
  --sort-by CreationTime --sort-order Descending \
  --query "jobSummaries[].{Name:jobName,Status:status,Created:creationTime}" \
  --output table

# -------------------------------------------------------------------------------------------
# |                                   ListEvaluationJobs                                    |
# +-----------------------------------+---------------------------------------+-------------+
# |              Created              |                 Name                  |   Status    |
# +-----------------------------------+---------------------------------------+-------------+
# |  2026-12-14T03:58:01.228855+00:00 |  deepseek-v3-2-judge-20261213-225749  |  InProgress |
# +-----------------------------------+---------------------------------------+-------------+

# status of one job, with the failure reason if any
aws bedrock get-evaluation-job --region $AWS_REGION \
  --job-identifier $JOB_ARN \
  --query "{status:status,fail:failureMessages}"
```

---

### Check out result

```sh
aws s3 ls s3://$BUCKET/evaluation/judge/ --recursive
aws s3 cp s3://$BUCKET/evaluation/judge/ ./eval-results/judge --recursive

# per-prompt scores + judge reasoning are in the *.jsonl output files
find ./eval-results/judge -name "*.jsonl"
```

- sanity check the judge:
  - read ~5 judged answers and compare the score and reasoning with your own judgment.
  - compare the scores per `category` to find the weak topics.
- scale up: set `DATASET=linux-qa` and run **Create Job** again.

![eval_model_ds_llm_judge](./img/eval_model_ds_llm_judge.png)

---

### Clear up

```sh
aws bedrock stop-evaluation-job --region $AWS_REGION --job-identifier $JOB_ARN
aws bedrock batch-delete-evaluation-job --region $AWS_REGION --job-identifiers $JOB_ARN

aws s3 rm s3://$BUCKET/evaluation/judge/ --recursive
aws s3 rm s3://$BUCKET/evaluation/datasets/ --recursive
rm -rf ./eval-results/judge
```
