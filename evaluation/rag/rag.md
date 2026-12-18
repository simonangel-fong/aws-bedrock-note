# Bedrock Evaluation: RAG

[Back](../../README.md)

- [Bedrock Evaluation: RAG](#bedrock-evaluation-rag)
  - [Lab: RAG Evaluation](#lab-rag-evaluation)
    - [Variables](#variables)
    - [Create the knowledge base](#create-the-knowledge-base)
    - [Prompt dataset](#prompt-dataset)
    - [Call Retrieve and build the dataset](#call-retrieve-and-build-the-dataset)
    - [Create Job: Retrieve only](#create-job-retrieve-only)
    - [List Jobs](#list-jobs)
    - [Check out result](#check-out-result)
    - [Clear up](#clear-up)

---

## Lab: RAG Evaluation

- Goal: evaluate the **retrieval** step of a knowledge base with a **judge model**, using the **AWS CLI** and a **custom prompt dataset**.
- Job type: **retrieve only** (`applicationType` = `RagEvaluation`). The judge scores the passages retrieved for each prompt. No answer is generated.
  - `Builtin.ContextRelevance`: are the retrieved passages relevant to the question?
  - `Builtin.ContextCoverage`: do the retrieved passages cover the ground truth in `referenceResponses`?
- Approach: **bring your own inference responses (BYOIR)**. We call `Retrieve` ourselves (with the managed search defaults) and put the passages in the dataset, so the job never calls the KB.
- Knowledge base: a simple **managed** knowledge base (see [mngd_kb.md](../../kb/mngd_kb.md)); the KB itself is not the focus.
- Test cases: [linux-rag-qa.jsonl](./lab_rag/linux-rag-qa.jsonl)
  - 15 questions that can be answered from the shared runbook `kb/sample_document/runbook-high-disk-usage.md`
  - each line has the `prompt` and the ground truth `referenceResponses`
  - format differs from the model-evaluation dataset (`linux-qa.jsonl`): RAG jobs use `conversationTurns`
- Judge model: `us.anthropic.claude-haiku-4-5-20251001-v1:0` via the `us.` cross-region inference profile.
- In BYOIR mode the job reads only the dataset from S3, so the eval role needs no knowledge-base permissions. The caller (you) needs `bedrock:Retrieve`.

> **Why BYOIR for a managed KB.** Letting the job call the KB does not work with a managed KB:
>
> - a retrieve-and-generate job fails with `This operation is not supported for managed knowledge bases` (the [RetrieveAndGenerate](https://docs.aws.amazon.com/bedrock/latest/APIReference/API_agent-runtime_RetrieveAndGenerate.html) API cannot be used with managed KBs).
> - a retrieve-only job fails at run time with `Incompatible configuration: vectorSearchConfiguration is not supported for managed knowledge bases. Use managedSearchConfiguration instead.` But the evaluation job config (AWS CLI 2.36.14) has no `managedSearchConfiguration`: `vectorSearchConfiguration` is the only, and a required, retrieval setting. The job is accepted and then fails, so there is no valid config to pass.
>
> Calling `Retrieve` outside the job avoids both.

---

### Variables

```sh
export AWS_REGION=us-east-1
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export BUCKET=$(terraform -chdir=terraform/project output -raw project_bucket_name)
export ROLE_ARN=$(terraform -chdir=terraform/project output -raw eval_role_arn)
export KB_ROLE_ARN=$(terraform -chdir=terraform/project output -raw kb_role_arn)

# judge (scores the retrieved passages)
export JUDGE_ID=us.anthropic.claude-haiku-4-5-20251001-v1:0

# confirm the CALLER has access to the judge (same access check the job does)
aws bedrock-runtime converse --region $AWS_REGION --model-id $JUDGE_ID \
  --messages '[{"role":"user","content":[{"text":"hi"}]}]' \
  --inference-config '{"maxTokens":10}' \
  --query 'output.message.content[0].text' --output text
```

---

### Create the knowledge base

Condensed from [mngd_kb.md](../../kb/mngd_kb.md). If you already have a managed KB with the runbook ingested, set `KB_ID` and skip this section.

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

echo $KB_ID

# wait for ACTIVE (2-5 minutes)
aws bedrock-agent get-knowledge-base --region $AWS_REGION --knowledge-base-id $KB_ID \
    --query 'knowledgeBase.status' --output text
# ACTIVE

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

echo $DS_ID

# upload the shared runbook and sync
aws s3 sync kb/sample_document/ s3://$BUCKET/kb-docs/runbooks/

export INGEST_ID=$(aws bedrock-agent start-ingestion-job --region $AWS_REGION \
    --knowledge-base-id $KB_ID --data-source-id $DS_ID \
    --query 'ingestionJob.ingestionJobId' --output text)

aws bedrock-agent get-ingestion-job --region $AWS_REGION \
    --knowledge-base-id $KB_ID --data-source-id $DS_ID --ingestion-job-id $INGEST_ID \
    --query 'ingestionJob.status' --output text
# COMPLETE

# quick check: Retrieve works on the KB before evaluating it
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
- `referenceResponses`: the ground truth answer. Required by `ContextCoverage`.
- a retrieve-only job allows **one turn** per conversation.
- BYOIR adds an `output` block to each line with the retrieved passages (built in the next step).

---

### Call Retrieve and build the dataset

[build_byoir_dataset.py](./lab_rag/build_byoir_dataset.py) calls `Retrieve` on the managed KB for each prompt and writes the passages into a BYOIR dataset:

```json
{"conversationTurns":[{"prompt":{...},"referenceResponses":[{...}],"output":{"knowledgeBaseIdentifier":"managed-kb","retrievedResults":{"retrievalResults":[{"name":"passage-1","content":{"text":"..."}}]}}}]}
```

```sh
# smoke test first: only the first 3 questions
head -n 3 evaluation/rag/lab_rag/linux-rag-qa.jsonl > evaluation/rag/lab_rag/linux-rag-qa-3.jsonl

# needs boto3 (pip install boto3)
python3 evaluation/rag/lab_rag/build_byoir_dataset.py $KB_ID     evaluation/rag/lab_rag/linux-rag-qa-3.jsonl evaluation/rag/lab_rag/linux-rag-qa-3-byoir.jsonl managed-kb 3

python3 evaluation/rag/lab_rag/build_byoir_dataset.py $KB_ID     evaluation/rag/lab_rag/linux-rag-qa.jsonl evaluation/rag/lab_rag/linux-rag-qa-byoir.jsonl managed-kb 3

aws s3 cp evaluation/rag/lab_rag/linux-rag-qa-3-byoir.jsonl s3://$BUCKET/evaluation/datasets/rag/linux-rag-qa-3-byoir.jsonl
aws s3 cp evaluation/rag/lab_rag/linux-rag-qa-byoir.jsonl   s3://$BUCKET/evaluation/datasets/rag/linux-rag-qa-byoir.jsonl
```

- `managed-kb` is the RAG source name; it must match `ragSourceIdentifier` in the job below.
- `Retrieve` runs with the managed defaults (hybrid search, managed reranking); the last argument is how many passages per question are kept and scored.

---

### Create Job: Retrieve only

- `applicationType` must be `RagEvaluation`, `taskType` is `General`.
- `evaluatorModelConfig` = the judge.
- `inferenceConfig.ragConfigs[].precomputedRagSourceConfig.retrieveSourceConfig` = use the passages in the dataset. `ragSourceIdentifier` must equal `knowledgeBaseIdentifier` in the dataset.

```sh
# the heredoc expands shell variables; an unset one becomes an empty string in the JSON
# (ParamValidation: "Invalid length ... value: 0"), so check first
for v in ROLE_ARN BUCKET JUDGE_ID; do
  [ -n "${!v}" ] || echo "MISSING: $v"
done

export DATASET=linux-rag-qa-3-byoir   # switch to linux-rag-qa-byoir for the full 15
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
        "precomputedRagSourceConfig": {
          "retrieveSourceConfig": { "ragSourceIdentifier": "managed-kb" }
        }
      }
    ]
  },
  "outputDataConfig": {
    "s3Uri": "s3://$BUCKET/evaluation/rag/retrieve/"
  }
}
EOF

export JOB_ARN=$(aws bedrock create-evaluation-job   --region $AWS_REGION   --cli-input-json file://evaluation/rag/lab_rag/rag-retrieve-job.json   --query jobArn --output text)

echo $JOB_ARN
```

---

### List Jobs

```sh
aws bedrock list-evaluation-jobs --max-items 5 \
  --sort-by CreationTime --sort-order Descending \
  --query "jobSummaries[].{Name:jobName,Status:status,Created:creationTime}" \
  --output table

# status of one job, with the failure reason if any
aws bedrock get-evaluation-job --region $AWS_REGION \
  --job-identifier $JOB_ARN \
  --query "{status:status,fail:failureMessages}"
```

---

### Check out result

```sh
aws s3 ls s3://$BUCKET/evaluation/rag/retrieve/ --recursive
aws s3 cp s3://$BUCKET/evaluation/rag/retrieve/ ./eval-results/rag --recursive

# per-prompt scores + judge reasoning are in the *.jsonl output files
find ./eval-results/rag -name "*.jsonl"
```

- sanity check the judge: read ~3 results and compare the score and reasoning with the retrieved passages.
- low `ContextRelevance` / `ContextCoverage` means a retrieval problem (document content, chunking, number of results).
- scale up: set `DATASET=linux-rag-qa-byoir` and run **Create Job** again.

---

### Clear up

```sh
aws bedrock stop-evaluation-job --region $AWS_REGION --job-identifier $JOB_ARN
aws bedrock batch-delete-evaluation-job --region $AWS_REGION --job-identifiers $JOB_ARN

aws s3 rm s3://$BUCKET/evaluation/rag/ --recursive
aws s3 rm s3://$BUCKET/evaluation/datasets/rag/ --recursive
rm -rf ./eval-results/rag

# knowledge base
aws bedrock-agent delete-data-source --region $AWS_REGION --knowledge-base-id $KB_ID --data-source-id $DS_ID
aws bedrock-agent delete-knowledge-base --region $AWS_REGION --knowledge-base-id $KB_ID
```
