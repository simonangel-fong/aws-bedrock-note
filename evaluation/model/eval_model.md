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
cat > evaluation/model/eval-config.json <<'EOF'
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
cat > evaluation/model/inference-config.json <<EOF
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
  --evaluation-config file://evaluation/model/eval-config.json       \
  --inference-config file://evaluation/model/inference-config.json   \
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

- test cases: 50 common DevOps engineer interview questions about Linux
