# Bedrock Evaluation: RAG

[Back](../../README.md)

- [Bedrock Evaluation: RAG](#bedrock-evaluation-rag)
  - [Lab: RAG Evaluation](#lab-rag-evaluation)
    - [Variables](#variables)
    - [Create the knowledge base](#create-the-knowledge-base)
    - [Prompt dataset](#prompt-dataset)
    - [Job 1: Retrieve and generate](#job-1-retrieve-and-generate)
    - [Job 2: Retrieve only](#job-2-retrieve-only)
    - [List Jobs](#list-jobs)
    - [Check out result](#check-out-result)
    - [Clear up](#clear-up)

---

## Lab: RAG Evaluation

- Goal: evaluate a knowledge base with a **judge model** using the **AWS CLI**, with a **custom prompt dataset**.
- Two job types (`applicationType` = `RagEvaluation`):
  - **Retrieve and generate**: Bedrock queries the KB, generates an answer with a generator model, and the judge scores the answer (`Correctness`, `Completeness`, `Faithfulness`, `Helpfulness`, citation metrics).
  - **Retrieve only**: Bedrock only queries the KB, and the judge scores the retrieved passages (`ContextRelevance`, `ContextCoverage`).
- Test cases: [linux-rag-qa.jsonl](./lab_rag/linux-rag-qa.jsonl)
  - 15 questions that can be answered from the shared runbook `kb/sample_document/runbook-high-disk-usage.md`
  - each line has the `prompt` and the ground truth `referenceResponses`
  - format differs from the model-evaluation dataset (`linux-qa.jsonl`): RAG jobs use `conversationTurns`
- Knowledge base: a simple managed knowledge base (see [mngd_kb.md](../../kb/mngd_kb.md)); the KB itself is not the focus.
- Judge model: `us.anthropic.claude-haiku-4-5-20251001-v1:0`, a different model from the generator (`amazon.nova-lite-v1:0`) to avoid self-preference bias. The evaluator and generator must be in the same Region.
- The eval role needs `bedrock:Retrieve` and `bedrock:RetrieveAndGenerate` on the knowledge base. This is in `06_iam_eval.tf`; run `terraform apply` first.

> **Check this first:** the AWS docs for RAG evaluation do not mention managed knowledge bases, and `RetrieveAndGenerate` is documented as unsupported for managed knowledge bases. If a job fails on the managed KB, point `KB_ID` at a self-managed knowledge base (for example the one from [kb_s3_vector.md](../../kb/kb_s3_vector.md)) and run the same jobs.

---

### Variables

```sh
export AWS_REGION=us-east-1
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export BUCKET=$(terraform -chdir=terraform/project output -raw project_bucket_name)
export ROLE_ARN=$(terraform -chdir=terraform/project output -raw eval_role_arn)
export KB_ROLE_ARN=$(terraform -chdir=terraform/project output -raw kb_role_arn)

# generator (answers the questions) and judge (scores the answers)
export GEN_MODEL_ARN=arn:aws:bedrock:$AWS_REGION::foundation-model/amazon.nova-lite-v1:0
export JUDGE_ID=us.anthropic.claude-haiku-4-5-20251001-v1:0

# confirm the CALLER has access to the judge (same access check the job does)
aws bedrock-runtime converse --region $AWS_REGION --model-id $JUDGE_ID \
  --messages '[{"role":"user","content":[{"text":"hi"}]}]' \
  --inference-config '{"maxTokens":10}' \
  --query 'output.message.content[0].text' --output text
```

---

### Create the knowledge base

Condensed from [mngd_kb.md](../../kb/mngd_kb.md): a managed KB with the managed embedding model, one S3 data source, and the shared runbook.

```sh
mkdir -p evaluation/rag/lab_rag

# knowledge base
cat > evaluation/rag/lab_rag/kb-config.json <<EOF
{
    "type": "MANAGED",
    "managedKnowledgeBaseConfiguration": {
        "embeddingModelType": "MANAGED"
    }
}
EOF

export KB_ID=$(aws bedrock-agent create-knowledge-base  \
    --region $AWS_REGION        \
    --name "rag-eval-kb"        \
    --role-arn "$KB_ROLE_ARN"   \
    --knowledge-base-configuration file://evaluation/rag/lab_rag/kb-config.json \
    --query 'knowledgeBase.knowledgeBaseId' --output text)

# wait for ACTIVE (2-5 minutes)
aws bedrock-agent get-knowledge-base --region $AWS_REGION --knowledge-base-id $KB_ID \
    --query 'knowledgeBase.status' --output text

# data source
cat > evaluation/rag/lab_rag/s3-connector-config.json <<EOF
{
    "type": "MANAGED_KNOWLEDGE_BASE_CONNECTOR",
    "managedKnowledgeBaseConnectorConfiguration": {
        "connectorParameters": {
            "type": "S3",
            "version": "1",
            "connectionConfiguration": {
                "bucketName": "${BUCKET}",
                "bucketOwnerAccountId": "${ACCOUNT_ID}"
            },
            "deletionProtectionConfiguration": { "enableDeletionProtection": false }
        }
    }
}
EOF

export DS_ID=$(aws bedrock-agent create-data-source \
    --region $AWS_REGION        \
    --name "S3-runbooks"        \
    --knowledge-base-id $KB_ID  \
    --data-source-configuration file://evaluation/rag/lab_rag/s3-connector-config.json  \
    --data-deletion-policy "DELETE" \
    --vector-ingestion-configuration '{"parsingConfiguration":{"parsingStrategy":"SMART_PARSING"}}' \
    --query 'dataSource.dataSourceId' --output text)

# upload the shared runbook and sync
aws s3 sync kb/sample_document/ s3://$BUCKET/kb-docs/runbooks/

export JOB_ID=$(aws bedrock-agent start-ingestion-job --region $AWS_REGION \
    --knowledge-base-id $KB_ID --data-source-id $DS_ID \
    --query 'ingestionJob.ingestionJobId' --output text)

aws bedrock-agent get-ingestion-job --region $AWS_REGION \
    --knowledge-base-id $KB_ID --data-source-id $DS_ID --ingestion-job-id $JOB_ID \
    --query 'ingestionJob.status' --output text
# COMPLETE

# quick check: the KB can answer from the runbook before evaluating it
aws bedrock-agent-runtime retrieve --region $AWS_REGION --knowledge-base-id $KB_ID \
    --retrieval-query '{"text": "What does df -i show?"}' \
    --query 'retrievalResults[0].content.text' --output text
```

---

### Prompt dataset

RAG evaluation datasets are JSON Lines (`.jsonl`, up to 1000 prompts). Each line holds one conversation:

```json
{"conversationTurns":[{"prompt":{"content":[{"text":"<user query>"}]},"referenceResponses":[{"content":[{"text":"<ground-truth answer>"}]}]}]}
```

- `prompt`: the question sent to the knowledge base.
- `referenceResponses`: the ground truth answer. Needed by `Correctness`, `Completeness` and `ContextCoverage`.
- when Bedrock invokes the KB, a retrieve-only job allows one turn per conversation; retrieve-and-generate allows up to 5.

```sh
# smoke test first: only the first 3 questions
head -n 3 evaluation/rag/lab_rag/linux-rag-qa.jsonl > evaluation/rag/lab_rag/linux-rag-qa-3.jsonl

aws s3 cp evaluation/rag/lab_rag/linux-rag-qa-3.jsonl s3://$BUCKET/evaluation/datasets/rag/linux-rag-qa-3.jsonl
aws s3 cp evaluation/rag/lab_rag/linux-rag-qa.jsonl   s3://$BUCKET/evaluation/datasets/rag/linux-rag-qa.jsonl
```

---

### Job 1: Retrieve and generate

- `applicationType` must be `RagEvaluation`, `taskType` is `General`.
- `evaluatorModelConfig` = the judge.
- `inferenceConfig.ragConfigs[].knowledgeBaseConfig.retrieveAndGenerateConfig` = the KB and the generator model.

```sh
export DATASET=linux-rag-qa-3   # switch to linux-rag-qa for the full 15
export JOB_NAME=rag-randg-$(date +%Y%m%d-%H%M%S)

cat > evaluation/rag/lab_rag/rag-randg-job.json <<EOF
{
  "jobName": "$JOB_NAME",
  "applicationType": "RagEvaluation",
  "roleArn": "$ROLE_ARN",
  "evaluationConfig": {
    "automated": {
      "datasetMetricConfigs": [
        {
          "taskType": "General",
          "dataset": {
            "name": "$DATASET",
            "datasetLocation": { "s3Uri": "s3://$BUCKET/evaluation/datasets/rag/$DATASET.jsonl" }
          },
          "metricNames": [
            "Builtin.Correctness",
            "Builtin.Completeness",
            "Builtin.Faithfulness",
            "Builtin.Helpfulness",
            "Builtin.CitationPrecision",
            "Builtin.CitationCoverage"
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
    "ragConfigs": [
      {
        "knowledgeBaseConfig": {
          "retrieveAndGenerateConfig": {
            "type": "KNOWLEDGE_BASE",
            "knowledgeBaseConfiguration": {
              "knowledgeBaseId": "$KB_ID",
              "modelArn": "$GEN_MODEL_ARN"
            }
          }
        }
      }
    ]
  },
  "outputDataConfig": {
    "s3Uri": "s3://$BUCKET/evaluation/rag/randg/"
  }
}
EOF

export RANDG_JOB_ARN=$(aws bedrock create-evaluation-job \
  --region $AWS_REGION \
  --cli-input-json file://evaluation/rag/lab_rag/rag-randg-job.json \
  --query jobArn --output text)

echo $RANDG_JOB_ARN
```

- metrics (reference-based): `Correctness` and `Completeness` compare the answer with `referenceResponses`.
- `Faithfulness` checks the answer against the retrieved passages (hallucination check); `CitationPrecision` and `CitationCoverage` check the citations.
- other metrics shown in the AWS examples: `Builtin.LogicalCoherence`, `Builtin.Harmfulness`, `Builtin.Stereotyping`, `Builtin.Refusal`.

---

### Job 2: Retrieve only

Scores the retrieval step alone, so you can tell if a bad answer comes from the retriever or the generator.

```sh
export JOB_NAME=rag-retrieve-$(date +%Y%m%d-%H%M%S)

cat > evaluation/rag/lab_rag/rag-retrieve-job.json <<EOF
{
  "jobName": "$JOB_NAME",
  "applicationType": "RagEvaluation",
  "roleArn": "$ROLE_ARN",
  "evaluationConfig": {
    "automated": {
      "datasetMetricConfigs": [
        {
          "taskType": "General",
          "dataset": {
            "name": "$DATASET",
            "datasetLocation": { "s3Uri": "s3://$BUCKET/evaluation/datasets/rag/$DATASET.jsonl" }
          },
          "metricNames": [
            "Builtin.ContextRelevance",
            "Builtin.ContextCoverage"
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
    "ragConfigs": [
      {
        "knowledgeBaseConfig": {
          "retrieveConfig": {
            "knowledgeBaseId": "$KB_ID",
            "knowledgeBaseRetrievalConfiguration": {
              "vectorSearchConfiguration": { "numberOfResults": 3 }
            }
          }
        }
      }
    ]
  },
  "outputDataConfig": {
    "s3Uri": "s3://$BUCKET/evaluation/rag/retrieve/"
  }
}
EOF

export RETRIEVE_JOB_ARN=$(aws bedrock create-evaluation-job \
  --region $AWS_REGION \
  --cli-input-json file://evaluation/rag/lab_rag/rag-retrieve-job.json \
  --query jobArn --output text)

echo $RETRIEVE_JOB_ARN
```

- `ContextRelevance`: are the retrieved passages relevant to the question?
- `ContextCoverage`: do the retrieved passages cover everything in `referenceResponses`? (needs `referenceResponses`)
- `vectorSearchConfiguration` is the documented retrieve setting for evaluation. A managed KB may reject it; the same note at the top applies.

---

### List Jobs

```sh
aws bedrock list-evaluation-jobs --max-items 5 \
  --sort-by CreationTime --sort-order Descending \
  --query "jobSummaries[].{Name:jobName,Status:status,Created:creationTime}" \
  --output table

# status of one job, with the failure reason if any
aws bedrock get-evaluation-job --region $AWS_REGION \
  --job-identifier $RANDG_JOB_ARN \
  --query "{status:status,fail:failureMessages}"
```

---

### Check out result

```sh
aws s3 ls s3://$BUCKET/evaluation/rag/ --recursive
aws s3 cp s3://$BUCKET/evaluation/rag/ ./eval-results/rag --recursive

# per-prompt scores + judge reasoning are in the *.jsonl output files
find ./eval-results/rag -name "*.jsonl"
```

- sanity check the judge: read ~3 judged answers and compare the score and reasoning with your own judgment.
- compare the two jobs:
  - low `ContextRelevance` / `ContextCoverage` = retrieval problem (chunking, embedding, number of results).
  - good retrieval but low `Correctness` / `Faithfulness` = generation problem (model, prompt template).
- scale up: set `DATASET=linux-rag-qa` and run the jobs again.

---

### Clear up

```sh
aws bedrock stop-evaluation-job --region $AWS_REGION --job-identifier $RANDG_JOB_ARN
aws bedrock stop-evaluation-job --region $AWS_REGION --job-identifier $RETRIEVE_JOB_ARN
aws bedrock batch-delete-evaluation-job --region $AWS_REGION --job-identifiers $RANDG_JOB_ARN $RETRIEVE_JOB_ARN

aws s3 rm s3://$BUCKET/evaluation/rag/ --recursive
aws s3 rm s3://$BUCKET/evaluation/datasets/rag/ --recursive
rm -rf ./eval-results/rag

# knowledge base
aws bedrock-agent delete-data-source --region $AWS_REGION --knowledge-base-id $KB_ID --data-source-id $DS_ID
aws bedrock-agent delete-knowledge-base --region $AWS_REGION --knowledge-base-id $KB_ID
```
