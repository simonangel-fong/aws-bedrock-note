# Bedrock Managed Knowledge Bases

[Back](../README.md)

- [Bedrock Managed Knowledge Bases](#bedrock-managed-knowledge-bases)
  - [Lab: Managed Knowledge Base](#lab-managed-knowledge-base)
    - [Create Managed Knowledge Base](#create-managed-knowledge-base)
      - [Setup Variable](#setup-variable)
      - [Create the knowledge base](#create-the-knowledge-base)
      - [Create a data source](#create-a-data-source)
      - [Upload documents to data source](#upload-documents-to-data-source)
      - [Sync the data source](#sync-the-data-source)
    - [Test](#test)
      - [Retrieve](#retrieve)
    - [Evaluation](#evaluation)
      - [Prompt Dataset](#prompt-dataset)
      - [Create Job: Retrieve only](#create-job-retrieve-only)
      - [List Jobs](#list-jobs)
      - [Check out result](#check-out-result)
    - [Cleanup](#cleanup)

---

## Lab: Managed Knowledge Base

### Create Managed Knowledge Base

#### Setup Variable

```sh
export AWS_REGION=us-east-1
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export BUCKET=$(terraform -chdir=terraform/project output -raw project_bucket_name)
export KB_ROLE_ARN=$(terraform -chdir=terraform/project output -raw kb_role_arn)
```

---

#### Create the knowledge base

```sh
# kb config
cat > kb/lab_managed_kb/config-kb.json <<EOF
{
    "type": "MANAGED",
    "managedKnowledgeBaseConfiguration": {
        "embeddingModelType": "MANAGED"
    }
}
EOF

# create kb
export KB_ID=$(aws bedrock-agent create-knowledge-base      \
    --region "$AWS_REGION"      \
    --name "my-managed-kb"      \
    --description "My managed knowledge base"   \
    --knowledge-base-configuration file://kb/lab_managed_kb/config-kb.json      \
    --query 'knowledgeBase.knowledgeBaseId'     \
    --role-arn "$KB_ROLE_ARN"                   \
    --output text)

echo "$KB_ID"
# 9VFATQJ9MF

# creation takes about 2-5 minutes; wait for ACTIVE
aws bedrock-agent get-knowledge-base    \
    --region "$AWS_REGION"      \
    --knowledge-base-id "$KB_ID"    \
    --query 'knowledgeBase.status'  \
    --output text

# ACTIVE
```

---

#### Create a data source

```sh
# data source config
cat > kb/lab_managed_kb/config-data-source-s3.json <<EOF
{
    "type": "MANAGED_KNOWLEDGE_BASE_CONNECTOR",
    "managedKnowledgeBaseConnectorConfiguration": {
        "mediaExtractionConfiguration": {
            "imageExtractionConfiguration": {
                "imageExtractionStatus": "ENABLED"
            }
        },
        "connectorParameters": {
            "type": "S3",
            "version": "1",
            "connectionConfiguration": {
                "bucketName": "${BUCKET}",
                "bucketOwnerAccountId": "${ACCOUNT_ID}"
            },
            "deletionProtectionConfiguration": {
                "enableDeletionProtection": false
            }
        }
    }
}
EOF

# ingestion config
cat > kb/lab_managed_kb/config-ingestion.json <<EOF
{
    "parsingConfiguration": {
        "parsingStrategy": "SMART_PARSING"
    }
}
EOF

# create data source
export DS_ID=$(aws bedrock-agent create-data-source     \
    --region "$AWS_REGION"      \
    --name "S3-connector"       \
    --description "S3 data source connector for Amazon Bedrock to use content in S3"        \
    --knowledge-base-id "$KB_ID"    \
    --data-source-configuration file://kb/lab_managed_kb/config-data-source-s3.json         \
    --vector-ingestion-configuration file://kb/lab_managed_kb/config-ingestion.json         \
    --data-deletion-policy "DELETE"     \
    --query 'dataSource.dataSourceId'   \
    --output text)

echo "$DS_ID"
# L03F8JPHMN
```

---

#### Upload documents to data source

```sh
# upload the shared sample runbooks
aws s3 sync kb/sample_document/ "s3://${BUCKET}/kb-docs/runbooks/"
# upload: kb/sample_document/runbook-high-disk-usage.md to s3://aws-bedrock-note-dev-us-east-1/kb-docs/runbooks/runbook-high-disk-usage.md

# verify
aws s3 ls "s3://${BUCKET}/kb-docs/runbooks/"
# 2026-12-17 12:41:45       6865 runbook-high-disk-usage.md
```

---

#### Sync the data source

```sh
# ingestion
export JOB_ID=$(aws bedrock-agent start-ingestion-job       \
    --region "$AWS_REGION"          \
    --knowledge-base-id "$KB_ID"    \
    --data-source-id "$DS_ID"       \
    --query 'ingestionJob.ingestionJobId'   \
    --output text)

echo $JOB_ID
# 2U02UDRLDW

# get ingestion job status
aws bedrock-agent get-ingestion-job     \
  --region "$AWS_REGION"          \
  --knowledge-base-id "$KB_ID"    \
  --data-source-id "$DS_ID"       \
  --ingestion-job-id "$JOB_ID"    \
  --query 'ingestionJob.{status:status,stats:statistics}'

# {
#     "status": "COMPLETE",
#     "stats": {
#         "numberOfDocumentsScanned": 4,
#         "numberOfMetadataDocumentsScanned": 0,
#         "numberOfNewDocumentsIndexed": 4,
#         "numberOfModifiedDocumentsIndexed": 0,
#         "numberOfMetadataDocumentsModified": 0,
#         "numberOfDocumentsDeleted": 0,
#         "numberOfDocumentsFailed": 0,
#         "numberOfDocumentsSkipped": 0
#     }
# }
```

---

### Test

#### Retrieve

```sh
export PROMPT="What should I do when the filesystem is out of inodes?"

aws bedrock-agent-runtime retrieve \
    --region "$AWS_REGION" \
    --knowledge-base-id "$KB_ID" \
    --retrieval-query "{\"text\": \"$PROMPT\"}" \
    --output json > kb/lab_managed_kb/output-retrieve.json

# show only the score, source and a snippet of each result
aws bedrock-agent-runtime retrieve      \
    --region "$AWS_REGION"              \
    --knowledge-base-id "$KB_ID"        \
    --retrieval-query "{\"text\": \"$PROMPT\"}"     \
    --query 'retrievalResults[].{score:score,source:location.s3Location.uri,text:content.text}'     \
    --output json > kb/lab_managed_kb/output-retrieve-score.json
```

Compare with reranking disabled:

```sh
# disable reranking
aws bedrock-agent-runtime retrieve      \
    --region "$AWS_REGION"              \
    --knowledge-base-id "$KB_ID"        \
    --retrieval-query "{\"text\": \"$PROMPT\"}"     \
    --retrieval-configuration '{"managedSearchConfiguration":{"rerankingModelType":"NONE"}}'        \
    --query 'retrievalResults[].{score:score,text:content.text}'                                    \
    --output json > kb/lab_managed_kb/output-retrieve-no-reranking.json
```

---

### Evaluation

#### Prompt Dataset

- `.jsonl` example:

```json
{
  "conversationTurns": [
    {
      "prompt": { "content": [{ "text": "<user query>" }] },
      "referenceResponses": [
        { "content": [{ "text": "<ground-truth answer>" }] }
      ]
    }
  ]
}
```

- upload sample prompt dataset

```sh
aws s3 cp kb/eval_sample/linux-rag-qa-3.jsonl   s3://$BUCKET/evaluation/datasets/rag/linux-rag-qa-3.jsonl
# upload: kb/eval_sample/linux-rag-qa-3.jsonl to s3://aws-bedrock-note-dev-us-east-1/evaluation/datasets/rag/linux-rag-qa-3.jsonl

aws s3 cp kb/eval_sample/linux-rag-qa.jsonl     s3://$BUCKET/evaluation/datasets/rag/linux-rag-qa.jsonl
# upload: kb/eval_sample/linux-rag-qa.jsonl to s3://aws-bedrock-note-dev-us-east-1/evaluation/datasets/rag/linux-rag-qa.jsonl
```

---

#### Create Job: Retrieve only

```sh
export DATASET=linux-rag-qa-3
export JOB_NAME=managed-kb-retrieve$(date +%Y%m%d-%H%M%S)
export JUDGE_ID=us.anthropic.claude-haiku-4-5-20251001-v1:0
export ROLE_ARN=$(terraform -chdir=terraform/project output -raw eval_role_arn)

cat > kb/lab_managed_kb/config-eval-job.json <<EOF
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

export JOB_ARN=$(aws bedrock create-evaluation-job \
  --region $AWS_REGION \
  --cli-input-json file://kb/lab_managed_kb/config-eval-job.json \
  --query jobArn --output text)

echo $JOB_ARN
# arn:aws:bedrock:us-east-1:099139718958:evaluation-job/z9n9zazjcggi
```

---

#### List Jobs

```sh
# list eval job
aws bedrock list-evaluation-jobs --max-items 5 \
  --sort-by CreationTime --sort-order Descending \
  --query "jobSummaries[].{Name:jobName,Status:status,Created:creationTime}" \
  --output table

# status of one job
aws bedrock get-evaluation-job --region $AWS_REGION \
  --job-identifier $JOB_ARN \
  --query "{status:status,fail:failureMessages}"
```

---

#### Check out result

```sh
aws s3 ls s3://$BUCKET/evaluation/rag/retrieve/ --recursive
aws s3 cp s3://$BUCKET/evaluation/rag/retrieve/ ./kb/lab_managed_kb/ --recursive

# per-prompt scores + judge reasoning are in the *.jsonl output files
find ./kb/lab_managed_kb/ -name "*.jsonl"
```

---

### Cleanup

```sh
# knowledge base
aws bedrock-agent delete-data-source --region $AWS_REGION --knowledge-base-id $KB_ID --data-source-id $DS_ID
aws bedrock-agent delete-knowledge-base --region $AWS_REGION --knowledge-base-id $KB_ID

aws bedrock stop-evaluation-job --region $AWS_REGION --job-identifier $JOB_ARN
aws bedrock batch-delete-evaluation-job --region $AWS_REGION --job-identifiers $JOB_ARN

aws s3 rm s3://$BUCKET/evaluation/rag/ --recursive
aws s3 rm s3://$BUCKET/evaluation/datasets/rag/ --recursive
rm -rf ./eval-results/rag


```
