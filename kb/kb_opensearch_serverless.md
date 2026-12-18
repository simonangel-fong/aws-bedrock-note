# Bedrock Self-managed Knowledge Bases - OpenSearch Serverless

[Back](../README.md)

- [Bedrock Self-managed Knowledge Bases - OpenSearch Serverless](#bedrock-self-managed-knowledge-bases---opensearch-serverless)
  - [Lab: Self-managed Knowledge Bases with OpenSearch Serverless](#lab-self-managed-knowledge-bases-with-opensearch-serverless)
    - [Create OpenSearch Serverless](#create-opensearch-serverless)
      - [Create collection](#create-collection)
      - [Create vector index](#create-vector-index)
    - [Create Knowledge Base](#create-knowledge-base)
      - [Create Knowledge Base](#create-knowledge-base-1)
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

## Lab: Self-managed Knowledge Bases with OpenSearch Serverless

### Create OpenSearch Serverless

#### Create collection

- Variables

```sh
export AWS_REGION=us-east-1
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export CALLER_ARN=$(aws sts get-caller-identity --query Arn --output text)
export KB_ROLE_ARN=$(terraform -chdir=terraform/project output -raw aoss_kb_role_arn)

export AOSS_COLLECTION=$(terraform -chdir=terraform/project output -raw aoss_collection_name)
```

- Policy

```sh
# encryption policy: AWS owned key
aws opensearchserverless create-security-policy     \
    --region "$AWS_REGION"          \
    --name "${AOSS_COLLECTION}-enc" \
    --type encryption               \
    --policy "{\"Rules\":[{\"ResourceType\":\"collection\",\"Resource\":[\"collection/${AOSS_COLLECTION}\"]}],\"AWSOwnedKey\":true}"

# {
#     "securityPolicyDetail": {
#         "type": "encryption",
#         "name": "kb-runbooks-enc",
#         "policyVersion": "MTc5NzYxODA0NDUzMF8x",
#         "policy": {
#             "Rules": [
#                 {
#                     "Resource": [
#                         "collection/kb-runbooks"
#                     ],
#                     "ResourceType": "collection"
#                 }
#             ],
#             "AWSOwnedKey": true
#         },
#         "createdDate": 1797618044530,
#         "lastModifiedDate": 1797618044530
#     }
# }

# network policy: public endpoint
aws opensearchserverless create-security-policy     \
    --region "$AWS_REGION"          \
    --name "${AOSS_COLLECTION}-net" \
    --type network                  \
    --policy "[{\"Rules\":[{\"ResourceType\":\"collection\",\"Resource\":[\"collection/${AOSS_COLLECTION}\"]},{\"ResourceType\":\"dashboard\",\"Resource\":[\"collection/${AOSS_COLLECTION}\"]}],\"AllowFromPublic\":true}]"

# {
#     "securityPolicyDetail": {
#         "type": "network",
#         "name": "kb-runbooks-net",
#         "policyVersion": "MTc5NzYxODA3MDYxOV8x",
#         "policy": [
#             {
#                 "Rules": [
#                     {
#                         "Resource": [
#                             "collection/kb-runbooks"
#                         ],
#                         "ResourceType": "collection"
#                     },
#                     {
#                         "Resource": [
#                             "collection/kb-runbooks"
#                         ],
#                         "ResourceType": "dashboard"
#                     }
#                 ],
#                 "AllowFromPublic": true
#             }
#         ],
#         "createdDate": 1797618070619,
#         "lastModifiedDate": 1797618070619
#     }
# }

# data access policy: the KB service role
cat > kb/lab_opensearch_serverless/config-data-access-policy.json <<EOF
[
    {
        "Rules": [
            {
                "ResourceType": "collection",
                "Resource": ["collection/${AOSS_COLLECTION}"],
                "Permission": [
                    "aoss:CreateCollectionItems",
                    "aoss:DescribeCollectionItems",
                    "aoss:UpdateCollectionItems"
                ]
            },
            {
                "ResourceType": "index",
                "Resource": ["index/${AOSS_COLLECTION}/*"],
                "Permission": [
                    "aoss:CreateIndex",
                    "aoss:DescribeIndex",
                    "aoss:UpdateIndex",
                    "aoss:DeleteIndex",
                    "aoss:ReadDocument",
                    "aoss:WriteDocument"
                ]
            }
        ],
        "Principal": ["${KB_ROLE_ARN}", "${CALLER_ARN}"]
    }
]
EOF

# access policy
aws opensearchserverless create-access-policy       \
    --region "$AWS_REGION"          \
    --name "${AOSS_COLLECTION}-access"  \
    --type data                     \
    --policy file://kb/lab_opensearch_serverless/config-data-access-policy.json

# {
#     "accessPolicyDetail": {
#         "type": "data",
#         "name": "kb-runbooks-access",
#         "policyVersion": "MTc5NzYxODEzMTQzOV8x",
#         "policy": [
#             {
#                 "Rules": [
#                     {
#                         "Resource": [
#                             "collection/kb-runbooks"
#                         ],
#                         "Permission": [
#                             "aoss:CreateCollectionItems",
#                             "aoss:DescribeCollectionItems",
#                             "aoss:UpdateCollectionItems"
#                         ],
#                         "ResourceType": "collection"
#                     },
#                     {
#                         "Resource": [
#                             "index/kb-runbooks/*"
#                         ],
#                         "Permission": [
#                             "aoss:CreateIndex",
#                             "aoss:DescribeIndex",
#                             "aoss:UpdateIndex",
#                             "aoss:DeleteIndex",
#                             "aoss:ReadDocument",
#                             "aoss:WriteDocument"
#                         ],
#                         "ResourceType": "index"
#                     }
#                 ],
#                 "Principal": [
#                     "arn:aws:iam::099139718958:role/aws-bedrock-note-dev-bedrock-kb-aoss",
#                     "arn:aws:iam::099139718958:user/wenhaofang"
#                 ]
#             }
#         ],
#         "createdDate": 1797618131439,
#         "lastModifiedDate": 1797618131439
#     }
# }
```

- Create collection

```sh

# create the collection
aws opensearchserverless create-collection  \
    --region "$AWS_REGION"          \
    --name "$AOSS_COLLECTION"       \
    --type VECTORSEARCH

# {
#     "createCollectionDetail": {
#         "id": "06eiv6h7a8629d49b9i2",
#         "name": "kb-runbooks",
#         "status": "CREATING",
#         "type": "VECTORSEARCH",
#         "arn": "arn:aws:aoss:us-east-1:099139718958:collection/06eiv6h7a8629d49b9i2",
#         "kmsKeyArn": "auto",
#         "standbyReplicas": "ENABLED",
#         "deletionProtection": "DISABLED",
#         "createdDate": 1797618204185,
#         "lastModifiedDate": 1797618204185
#     }
# }

# wait for ACTIVE
aws opensearchserverless batch-get-collection   \
    --region "$AWS_REGION"          \
    --names "$AOSS_COLLECTION"      \
    --query 'collectionDetails[0].status' --output text

# ACTIVE
```

- Get metadata

```sh
export COLLECTION_ID=$(aws opensearchserverless batch-get-collection    \
    --region "$AWS_REGION" --names "$AOSS_COLLECTION"   \
    --query 'collectionDetails[0].id' --output text)

echo "$COLLECTION_ID"
# 06eiv6h7a8629d49b9i2

export COLLECTION_ARN=$(aws opensearchserverless batch-get-collection   \
    --region "$AWS_REGION" --names "$AOSS_COLLECTION"   \
    --query 'collectionDetails[0].arn' --output text)

echo "$COLLECTION_ARN"
# arn:aws:aoss:us-east-1:099139718958:collection/06eiv6h7a8629d49b9i2

export COLLECTION_ENDPOINT=$(aws opensearchserverless batch-get-collection  \
    --region "$AWS_REGION" --names "$AOSS_COLLECTION"   \
    --query 'collectionDetails[0].collectionEndpoint' --output text)

echo "$COLLECTION_ENDPOINT"
# https://06eiv6h7a8629d49b9i2.us-east-1.aoss.amazonaws.com
```

---

#### Create vector index

The index mapping must match the embedding model and the field names passed to the knowledge base.

| Field              | Mapping                      | Notes                                              |
| ------------------ | ---------------------------- | -------------------------------------------------- |
| `embeddings`       | `knn_vector`, dimension 1024 | Titan V2 dimension; faiss/hnsw, Euclidean (`l2`)   |
| `text`             | `text`                       | Bedrock stores the chunk text here                 |
| `bedrock-metadata` | `text`, `index: false`       | Bedrock stores source metadata here (not searched) |

```sh
export AOSS_INDEX=$(terraform -chdir=terraform/project output -raw aoss_index_name)

# index mapping config
cat > kb/lab_opensearch_serverless/config-index-mapping.json <<EOF
{
    "settings": {
        "index": {
            "knn": true
        }
    },
    "mappings": {
        "properties": {
            "embeddings": {
                "type": "knn_vector",
                "dimension": 1024,
                "method": {
                    "name": "hnsw",
                    "engine": "faiss",
                    "space_type": "l2"
                }
            },
            "text": {
                "type": "text"
            },
            "bedrock-metadata": {
                "type": "text",
                "index": false
            }
        }
    }
}
EOF

# the data access policy takes up to a minute to propagate; a 403 here means wait and retry
sleep 60

awscurl --service aoss --region "$AWS_REGION"   \
    -X PUT                                      \
    -H "Content-Type: application/json"         \
    -d @kb/lab_opensearch_serverless/config-index-mapping.json     \
    "${COLLECTION_ENDPOINT}/${AOSS_INDEX}"

# {"acknowledged":true,"shards_acknowledged":true,"index":"kb-runbooks-index"}
```

---

### Create Knowledge Base

#### Create Knowledge Base

```sh
export EMBED_MODEL_ARN="arn:aws:bedrock:${AWS_REGION}::foundation-model/amazon.titan-embed-text-v2:0"

# kb config
cat > kb/lab_opensearch_serverless/config-kb.json <<EOF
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
cat > kb/lab_opensearch_serverless/config-storage.json <<EOF
{
    "type": "OPENSEARCH_SERVERLESS",
    "opensearchServerlessConfiguration": {
        "collectionArn": "${COLLECTION_ARN}",
        "vectorIndexName": "${AOSS_INDEX}",
        "fieldMapping": {
            "vectorField": "embeddings",
            "textField": "text",
            "metadataField": "bedrock-metadata"
        }
    }
}
EOF

# create kb
export KB_ID=$(aws bedrock-agent create-knowledge-base      \
    --region "$AWS_REGION"      \
    --name "my-aoss-kb"         \
    --role-arn "$KB_ROLE_ARN"   \
    --description "Self-managed knowledge base with OpenSearch Serverless"  \
    --knowledge-base-configuration file://kb/lab_opensearch_serverless/config-kb.json   \
    --storage-configuration file://kb/lab_opensearch_serverless/config-storage.json     \
    --query 'knowledgeBase.knowledgeBaseId'     \
    --output text)

echo "$KB_ID"
# VDDOMPIXCS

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
cat > kb/lab_opensearch_serverless/config-data-source-s3.json <<EOF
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
cat > kb/lab_opensearch_serverless/config-ingestion.json <<EOF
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

# Create data source
export DS_ID=$(aws bedrock-agent create-data-source     \
    --region "$AWS_REGION"      \
    --name "S3-runbooks"        \
    --knowledge-base-id "$KB_ID"    \
    --data-source-configuration file://kb/lab_opensearch_serverless/config-data-source-s3.json  \
    --vector-ingestion-configuration file://kb/lab_opensearch_serverless/config-ingestion.json  \
    --data-deletion-policy "DELETE"     \
    --query 'dataSource.dataSourceId'   \
    --output text)

echo "$DS_ID"
# 1JUF96URPU
```

---

#### Upload documents to data source

```sh
aws s3 sync kb/sample_document/ "s3://${BUCKET_DS}/kb-docs/runbooks/"

aws s3 ls "s3://${BUCKET_DS}/kb-docs/runbooks/"
# 2026-12-17 12:41:45       6865 runbook-high-disk-usage.mds
```

---

#### Sync the data source

```sh
export JOB_ID=$(aws bedrock-agent start-ingestion-job       \
    --region "$AWS_REGION"          \
    --knowledge-base-id "$KB_ID"    \
    --data-source-id "$DS_ID"       \
    --query 'ingestionJob.ingestionJobId'   \
    --output text)

echo "$JOB_ID"
# TLLYLB6XSK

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

# confirm index
awscurl --service aoss --region "$AWS_REGION"   \
    -X POST                                     \
    -H "Content-Type: application/json"         \
    -d '{"size": 1, "_source": ["text"]}'       \
    "${COLLECTION_ENDPOINT}/${AOSS_INDEX}/_search"

# {"took":95,"timed_out":false,"_shards":{"total":0,"successful":0,"skipped":0,"failed":0},"hits":{"total":{"value":9,"relation":"eq"},"max_score":1.0,"hits":[{"_index":"kb-runbooks-index","_id":"1%3A0%3AKgh8iqIBFcH3IHZErEUb","_score":1.0,"_source":{"text":"# Runbook: High Disk Usage on Linux Hosts\nField Value\nRunbook ID RBINFRA004 Service Linux EC2 instances (application and database hosts) Alert names `DiskUsageHigh` (warning, >= 80%), `DiskUsageCritical` (critical, >= 90%) Severity SEV3 at 80%, SEV2 at 90%, SEV1 if the filesystem reaches 100% on a production host Owner Platform / SRE team Last reviewed 20261201"}}]}}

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
    --output json > kb/lab_opensearch_serverless/output-retrieve.json

# get retrieve score
aws bedrock-agent-runtime retrieve      \
    --region "$AWS_REGION"              \
    --knowledge-base-id "$KB_ID"        \
    --retrieval-query "{\"text\": \"$PROMPT\"}"     \
    --query 'retrievalResults[].{score:score,source:location.s3Location.uri,text:content.text}'     \
    --output json > kb/lab_opensearch_serverless/output-retrieve-score.json

# get hybrid
aws bedrock-agent-runtime retrieve      \
    --region "$AWS_REGION"              \
    --knowledge-base-id "$KB_ID"        \
    --retrieval-query "{\"text\": \"$PROMPT\"}"     \
    --retrieval-configuration '{"vectorSearchConfiguration":{"numberOfResults":3,"overrideSearchType":"HYBRID"}}'   \
    --query 'retrievalResults[].{score:score,text:content.text}'        \
    --output json > kb/lab_opensearch_serverless/output-retrieve-hybrid.json
```

---

#### Retrieve and generate

```sh
export MODEL_ID=amazon.nova-lite-v1:0

# retrieve-generate config
cat > kb/lab_opensearch_serverless/config-retrieve-generate.json <<EOF
{
    "type": "KNOWLEDGE_BASE",
    "knowledgeBaseConfiguration": {
        "knowledgeBaseId": "${KB_ID}",
        "modelArn": "arn:aws:bedrock:${AWS_REGION}::foundation-model/${MODEL_ID}",
        "retrievalConfiguration": {
            "vectorSearchConfiguration": {
                "numberOfResults": 3
            }
        }
    }
}
EOF

# get retrieve-generate
aws bedrock-agent-runtime retrieve-and-generate     \
    --region "$AWS_REGION"                          \
    --input "{\"text\": \"$PROMPT\"}"       \
    --retrieve-and-generate-configuration file://kb/lab_opensearch_serverless/config-retrieve-generate.json   \
    --output json > kb/lab_opensearch_serverless/output-retrieve-generate.json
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

- OpenSearch Serverless supports hybrid (vector + keyword) search, so run the job once per search type and compare.

```sh
export DATASET=linux-rag-qa
export JUDGE_ID=us.anthropic.claude-haiku-4-5-20251001-v1:0
export ROLE_ARN=$(terraform -chdir=terraform/project output -raw eval_role_arn)
export SEARCH_TYPE=SEMANTIC     # SEMANTIC | HYBRID
export SEARCH_TYPE_LC=$(echo "$SEARCH_TYPE" | tr '[:upper:]' '[:lower:]')
export JOB_NAME=aoss-retrieve-${SEARCH_TYPE_LC}-$(date +%Y%m%d-%H%M%S)

cat > kb/lab_opensearch_serverless/config-eval-job-${SEARCH_TYPE_LC}.json <<EOF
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
              "vectorSearchConfiguration": {
                "numberOfResults": 3,
                "overrideSearchType": "$SEARCH_TYPE"
              }
            }
          }
        }
      }
    ]
  },
  "outputDataConfig": {
    "s3Uri": "s3://${BUCKET_DS}/evaluation/rag/aoss/retrieve-${SEARCH_TYPE_LC}/"
  }
}
EOF

export JOB_ARN=$(aws bedrock create-evaluation-job  \
    --region "$AWS_REGION"      \
    --cli-input-json file://kb/lab_opensearch_serverless/config-eval-job-${SEARCH_TYPE_LC}.json   \
    --query jobArn --output text)

echo "$JOB_ARN"
# arn:aws:bedrock:us-east-1:099139718958:evaluation-job/lse9v09oam9l

```

---

#### List Jobs

```sh
# list eval jobs
aws bedrock list-evaluation-jobs --region "$AWS_REGION" --max-items 5  \
    --name-contains aoss-retrieve       \
    --sort-by CreationTime --sort-order Descending  \
    --query "jobSummaries[].{Name:jobName,Status:status,Created:creationTime}"  \
    --output table

# ----------------------------------------------------------------------------------------------
# |                                     ListEvaluationJobs                                     |
# +-----------------------------------+------------------------------------------+-------------+
# |              Created              |                  Name                    |   Status    |
# +-----------------------------------+------------------------------------------+-------------+
# |  2026-12-18T19:35:00.620484+00:00 |  aoss-retrieve-semantic-20261218-143457  |  InProgress |
# +-----------------------------------+------------------------------------------+-------------+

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
aws s3 ls "s3://${BUCKET_DS}/evaluation/rag/aoss/" --recursive
aws s3 cp "s3://${BUCKET_DS}/evaluation/rag/aoss/" ./kb/lab_opensearch_serverless/eval-result/ --recursive

# per-prompt scores + judge reasoning are in the *.jsonl output files
find ./kb/lab_opensearch_serverless/eval-result/ -name "*.jsonl"
```

---

![eval_rag_opensearch_serverless](./img/eval_rag_opensearch_serverless.png)

- Interpretation:
  - `Builtin.ContextRelevance`: how relevant the retrieved chunks are to the query (0–1).
  - `Builtin.ContextCoverage`: how much of the ground-truth answer is covered by the retrieved chunks (0–1).
  - `SEMANTIC` vs `HYBRID`: hybrid usually helps when queries contain exact terms (alert names, commands, runbook IDs) that pure vector similarity can miss.

---

### Cleanup

```sh
# remove data source
aws bedrock-agent delete-data-source --region "$AWS_REGION" --knowledge-base-id "$KB_ID" --data-source-id "$DS_ID"
# remove kb
aws bedrock-agent delete-knowledge-base --region "$AWS_REGION" --knowledge-base-id "$KB_ID"

# remove collection
aws opensearchserverless delete-collection --region "$AWS_REGION" --id "$COLLECTION_ID"

# remove policies 
aws opensearchserverless delete-access-policy   --region "$AWS_REGION" --name "${AOSS_COLLECTION}-access" --type data
aws opensearchserverless delete-security-policy --region "$AWS_REGION" --name "${AOSS_COLLECTION}-net"    --type network
aws opensearchserverless delete-security-policy --region "$AWS_REGION" --name "${AOSS_COLLECTION}-enc"    --type encryption

# evaluation jobs and artifacts
export JOB_ARNS=$(aws bedrock list-evaluation-jobs --region "$AWS_REGION" --name-contains aoss-retrieve --query "jobSummaries[].jobArn" --output text)
aws bedrock batch-delete-evaluation-job --region "$AWS_REGION" --job-identifiers $JOB_ARNS

aws s3 rm "s3://${BUCKET_DS}/evaluation/rag/aoss/" --recursive
aws s3 rm "s3://${BUCKET_DS}/evaluation/datasets/rag/" --recursive
rm -rf ./kb/lab_opensearch_serverless/eval-result
```
