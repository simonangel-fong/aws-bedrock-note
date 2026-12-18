# Bedrock Self-managed Knowledge Bases - S3 Vectors

[Back](../README.md)

- [Bedrock Self-managed Knowledge Bases - S3 Vectors](#bedrock-self-managed-knowledge-bases---s3-vectors)
  - [Lab: Self-managed Knowledge Bases with S3 Vectors](#lab-self-managed-knowledge-bases-with-s3-vectors)
    - [Create S3 Vectors](#create-s3-vectors)
      - [Create S3 vector bucket and index](#create-s3-vector-bucket-and-index)
      - [Create knowledge base](#create-knowledge-base)
      - [Create a data source](#create-a-data-source)
      - [Upload documents to data source](#upload-documents-to-data-source)
      - [Sync the data source](#sync-the-data-source)
    - [Test](#test)
      - [Retrieve](#retrieve)
      - [Retrieve and generate](#retrieve-and-generate)
    - [Evaluation](#evaluation)
      - [Prompt Dataset](#prompt-dataset)
      - [Create Job: Retrieve only](#create-job-retrieve-only)
      - [List Jobs](#list-jobs)
      - [Check out result](#check-out-result)
    - [Cleanup](#cleanup)

---

## Lab: Self-managed Knowledge Bases with S3 Vectors

### Create S3 Vectors

- Setup Variable

```sh
export AWS_REGION=us-east-1
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export VECTOR_BUCKET=$(terraform -chdir=terraform/project output -raw vector_bucket_name)
export VECTOR_INDEX=$(terraform -chdir=terraform/project output -raw vector_index_name)

```

---

#### Create S3 vector bucket and index

```sh
# create S3 vector bucket
aws s3vectors create-vector-bucket  \
    --region "$AWS_REGION"          \
    --vector-bucket-name "$VECTOR_BUCKET"

# {
#     "vectorBucketArn": "arn:aws:s3vectors:us-east-1:099139718958:bucket/bedrock-note-dev-vectors-us-east-1"
# }

# get the ARNs
export VECTOR_BUCKET_ARN=$(aws s3vectors get-vector-bucket  \
    --region "$AWS_REGION"          \
    --vector-bucket-name "$VECTOR_BUCKET"   \
    --query 'vectorBucket.vectorBucketArn' --output text)

# confirm vector bucket
echo "$VECTOR_BUCKET_ARN"
# arn:aws:s3vectors:us-east-1:099139718958:bucket/bedrock-note-dev-vectors-us-east-1


# create vector indexes: dimension = 1024(Titan Text Embeddings)
aws s3vectors create-index          \
    --region "$AWS_REGION"          \
    --index-name "$VECTOR_INDEX"    \
    --vector-bucket-name "$VECTOR_BUCKET"   \
    --data-type float32             \
    --dimension 1024                \
    --distance-metric cosine        \
    --metadata-configuration '{"nonFilterableMetadataKeys":["AMAZON_BEDROCK_TEXT","AMAZON_BEDROCK_METADATA"]}'

# {
#     "indexArn": "arn:aws:s3vectors:us-east-1:099139718958:bucket/bedrock-note-dev-vectors-us-east-1/index/kb-runbooks"
# }


# confirm vector index
export VECTOR_INDEX_ARN=$(aws s3vectors get-index   \
    --region "$AWS_REGION"          \
    --vector-bucket-name "$VECTOR_BUCKET"   \
    --index-name "$VECTOR_INDEX"    \
    --query 'index.indexArn' --output text)

echo "$VECTOR_INDEX_ARN"
# arn:aws:s3vectors:us-east-1:099139718958:bucket/bedrock-note-dev-vectors-us-east-1/index/kb-runbooks
```

---

#### Create knowledge base

```sh
export EMBED_MODEL_ARN="arn:aws:bedrock:${AWS_REGION}::foundation-model/amazon.titan-embed-text-v2:0"
export KB_ROLE_ARN=$(terraform -chdir=terraform/project output -raw s3_vectors_kb_role_arn)

# kb config
cat > kb/lab_s3_vector/config-kb.json <<EOF
{
    "type": "VECTOR",
    "vectorKnowledgeBaseConfiguration": {
        "embeddingModelArn": "${EMBED_MODEL_ARN}",
        "embeddingModelConfiguration": {
            "bedrockEmbeddingModelConfiguration": {
                "dimensions": 1024,
                "embeddingDataType": "FLOAT32"
            }
        }
    }
}
EOF

# storage config
cat > kb/lab_s3_vector/config-storage.json <<EOF
{
    "type": "S3_VECTORS",
    "s3VectorsConfiguration": {
        "indexArn": "${VECTOR_INDEX_ARN}"
    }
}
EOF

# create kb
export KB_ID=$(aws bedrock-agent create-knowledge-base      \
    --region "$AWS_REGION"      \
    --name "my-s3-vector-kb"    \
    --role-arn "$KB_ROLE_ARN"   \
    --description "Self-managed knowledge base with S3 Vectors"     \
    --knowledge-base-configuration file://kb/lab_s3_vector/config-kb.json   \
    --storage-configuration file://kb/lab_s3_vector/config-storage.json     \
    --query 'knowledgeBase.knowledgeBaseId'     \
    --output text)

echo "$KB_ID"
# DVZFPZBR6T

# confirm kb status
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
export BUCKET_DS=$(terraform -chdir=terraform/project output -raw project_bucket_name)

# data source config
cat > kb/lab_s3_vector/config-data-source-s3.json <<EOF
{
    "type": "S3",
    "s3Configuration": {
        "bucketArn": "arn:aws:s3:::${BUCKET_DS}",
        "bucketOwnerAccountId": "${ACCOUNT_ID}",
        "inclusionPrefixes": ["kb-docs/runbooks/"]
    }
}
EOF

# ingestion config
cat > kb/lab_s3_vector/config-ingestion.json <<EOF
{
    "chunkingConfiguration": {
        "chunkingStrategy": "FIXED_SIZE",
        "fixedSizeChunkingConfiguration": {
            "maxTokens": 300,
            "overlapPercentage": 20
        }
    }
}
EOF

# create data source
export DS_ID=$(aws bedrock-agent create-data-source     \
    --region "$AWS_REGION"      \
    --name "S3-runbooks"        \
    --knowledge-base-id "$KB_ID"    \
    --data-source-configuration file://kb/lab_s3_vector/config-data-source-s3.json  \
    --vector-ingestion-configuration file://kb/lab_s3_vector/config-ingestion.json  \
    --data-deletion-policy "DELETE"     \
    --query 'dataSource.dataSourceId'   \
    --output text)

echo "$DS_ID"
# ZWFAGQZURS
```

---

#### Upload documents to data source

```sh
aws s3 sync kb/sample_document/ "s3://${BUCKET_DS}/kb-docs/runbooks/"

aws s3 ls "s3://${BUCKET_DS}/kb-docs/runbooks/"
# 2026-12-17 12:41:45       6865 runbook-high-disk-usage.md
```

---

#### Sync the data source

```sh
# create sync job
export JOB_ID=$(aws bedrock-agent start-ingestion-job       \
    --region "$AWS_REGION"          \
    --knowledge-base-id "$KB_ID"    \
    --data-source-id "$DS_ID"       \
    --query 'ingestionJob.ingestionJobId'   \
    --output text)

echo "$JOB_ID"
# UKIBLKRKTO

# get ingestion job
aws bedrock-agent get-ingestion-job     \
    --region "$AWS_REGION"          \
    --knowledge-base-id "$KB_ID"    \
    --data-source-id "$DS_ID"       \
    --ingestion-job-id "$JOB_ID"    \
    --query 'ingestionJob.{status:status,stats:statistics}'

# {
#     "status": "COMPLETE",
#     "stats": {
#         "numberOfDocumentsScanned": 1,
#         "numberOfMetadataDocumentsScanned": 0,
#         "numberOfNewDocumentsIndexed": 1,
#         "numberOfModifiedDocumentsIndexed": 0,
#         "numberOfMetadataDocumentsModified": 0,
#         "numberOfDocumentsDeleted": 0,
#         "numberOfDocumentsFailed": 0,
#         "numberOfDocumentsSkipped": 0
#     }
# }

# confirm in vector
aws s3vectors list-vectors          \
    --region "$AWS_REGION"          \
    --vector-bucket-name "$VECTOR_BUCKET"   \
    --index-name "$VECTOR_INDEX"    \
    --max-results 3                 \
    --query 'vectors[].key'

# [
#     "5862bc88-1bf9-4e6d-bf56-9d12110461f9",
#     "09124100-6195-4370-be6a-c733acbc9eb6",
#     "17f449d3-91d4-4147-b376-557740947576"
# ]
```

---

### Test

#### Retrieve

```sh
export PROMPT="What should I do when the filesystem is out of inodes?"

# get retrieve
aws bedrock-agent-runtime retrieve      \
    --region "$AWS_REGION"              \
    --knowledge-base-id "$KB_ID"        \
    --retrieval-query "{\"text\": \"$PROMPT\"}"     \
    --retrieval-configuration '{"vectorSearchConfiguration":{"numberOfResults":3}}'                 \
    --output json > kb/lab_s3_vector/output-retrieve.json

# get retrieve score
aws bedrock-agent-runtime retrieve      \
    --region "$AWS_REGION"              \
    --knowledge-base-id "$KB_ID"        \
    --retrieval-query "{\"text\": \"$PROMPT\"}"     \
    --query 'retrievalResults[].{score:score,source:location.s3Location.uri,text:content.text}'     \
    --output json > kb/lab_managed_kb/output-retrieve-score.json

```

---

#### Retrieve and generate

```sh
export MODEL_ID=amazon.nova-lite-v1:0

cat > kb/lab_s3_vector/config-retrieve-generate.json << EOF
{
    "type": "KNOWLEDGE_BASE",
    "knowledgeBaseConfiguration": {
        "knowledgeBaseId": "${KB_ID}",
        "modelArn": "arn:aws:bedrock:${AWS_REGION}::foundation-model/${MODEL_ID}",
        "retrievalConfiguration": {"vectorSearchConfiguration":
            {"numberOfResults": 3}
        }
    }
}
EOF

aws bedrock-agent-runtime retrieve-and-generate     \
    --region "$AWS_REGION"                  \
    --input "{\"text\": \"$PROMPT\"}"       \
    --retrieve-and-generate-configuration file://kb/lab_s3_vector/config-retrieve-generate.json     \
    --output json > kb/lab_s3_vector/output-retrieve-generate.json

```

---

### Evaluation

#### Prompt Dataset

- `.jsonl` example (one JSON object per line):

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
aws s3 cp kb/sample_eval/linux-rag-qa-3.jsonl "s3://${BUCKET_DS}/evaluation/datasets/rag/linux-rag-qa-3.jsonl"
# upload: kb/sample_eval/linux-rag-qa-3.jsonl to s3://aws-bedrock-note-dev-us-east-1/evaluation/datasets/rag/linux-rag-qa-3.jsonl
```

---

#### Create Job: Retrieve only

```sh
# smoke test
# export DATASET=linux-rag-qa-3

export DATASET=linux-rag-qa
export JOB_NAME=s3-vector-retrieve-$(date +%Y%m%d-%H%M%S)
export JUDGE_ID=us.anthropic.claude-haiku-4-5-20251001-v1:0
export ROLE_ARN=$(terraform -chdir=terraform/project output -raw eval_role_arn)

cat > kb/lab_s3_vector/config-eval-job.json <<EOF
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
            "datasetLocation": { "s3Uri": "s3://${BUCKET_DS}/evaluation/datasets/rag/$DATASET.jsonl" }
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
    "s3Uri": "s3://${BUCKET_DS}/evaluation/rag/s3-vector/retrieve/"
  }
}
EOF

export JOB_ARN=$(aws bedrock create-evaluation-job  \
    --region "$AWS_REGION"      \
    --cli-input-json file://kb/lab_s3_vector/config-eval-job.json   \
    --query jobArn --output text)

echo "$JOB_ARN"
# arn:aws:bedrock:us-east-1:099139718958:evaluation-job/iuedat43w5de
```

---

#### List Jobs

```sh
# list eval jobs
aws bedrock list-evaluation-jobs --region "$AWS_REGION" --max-items 5  \
    --sort-by CreationTime --sort-order Descending  \
    --query "jobSummaries[].{Name:jobName,Status:status,Created:creationTime}"  \
    --output table

# ------------------------------------------------------------------------------------------
# |                                   ListEvaluationJobs                                   |
# +-----------------------------------+--------------------------------------+-------------+
# |              Created              |                Name                  |   Status    |
# +-----------------------------------+--------------------------------------+-------------+
# |  2026-12-18T17:43:47.652998+00:00 |  s3-vector-retrieve-20261218-124327  |  InProgress |
# +-----------------------------------+--------------------------------------+-------------+

# status of one job
aws bedrock get-evaluation-job --region "$AWS_REGION"   \
    --job-identifier "$JOB_ARN"     \
    --query "{status:status,fail:failureMessages}"

# {
#     "status": "Completed",
#     "fail": null
# }
```

---

#### Check out result

```sh
aws s3 ls "s3://${BUCKET_DS}/evaluation/rag/s3-vector/retrieve/" --recursive

aws s3 cp "s3://${BUCKET_DS}/evaluation/rag/s3-vector/retrieve/" ./kb/lab_s3_vector/eval-result/ --recursive

# per-prompt scores + judge reasoning are in the *.jsonl output files
find ./kb/lab_s3_vector/eval-result/ -name "*.jsonl"
```

---

![eval_rag_s3_vector](./img/eval_rag_s3_vector.png)

- Interpretation:
  - `Builtin.ContextRelevance`: how relevant the retrieved chunks are to the query (0–1).
  - `Builtin.ContextCoverage`: how much of the ground-truth answer is covered by the retrieved chunks (0–1).
  - Low scores: tune chunk size/overlap, `numberOfResults`, or the embedding model, then re-sync and re-run.

---

### Cleanup

```sh
# remove data source
aws bedrock-agent delete-data-source --region "$AWS_REGION" --knowledge-base-id "$KB_ID" --data-source-id "$DS_ID"

# remove kb
aws bedrock-agent delete-knowledge-base --region "$AWS_REGION" --knowledge-base-id "$KB_ID"

# remove vector index
aws s3vectors delete-index --region "$AWS_REGION" --vector-bucket-name "$VECTOR_BUCKET" --index-name "$VECTOR_INDEX"

# remove vector bucket
aws s3vectors delete-vector-bucket --region "$AWS_REGION" --vector-bucket-name "$VECTOR_BUCKET"

# remove evaluation job and artifacts
aws bedrock stop-evaluation-job --region "$AWS_REGION" --job-identifier "$JOB_ARN"
aws bedrock batch-delete-evaluation-job --region "$AWS_REGION" --job-identifiers "$JOB_ARN"
aws s3 rm "s3://${BUCKET_DS}/evaluation/rag/s3-vector/" --recursive
aws s3 rm "s3://${BUCKET_DS}/evaluation/datasets/rag/" --recursive
rm -rf ./kb/lab_s3_vector/eval-result
```

---
