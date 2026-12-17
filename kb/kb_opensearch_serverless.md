# Bedrock Self-managed Knowledge Bases - OpenSearch Serverless

[Back](../README.md)

- [Bedrock Self-managed Knowledge Bases - OpenSearch Serverless](#bedrock-self-managed-knowledge-bases---opensearch-serverless)
  - [Lab: Self-managed Knowledge Bases with OpenSearch Serverless](#lab-self-managed-knowledge-bases-with-opensearch-serverless)
    - [Setup Variable](#setup-variable)
    - [Create OpenSearch Serverless collection](#create-opensearch-serverless-collection)
    - [Create vector index](#create-vector-index)
    - [Create knowledge base](#create-knowledge-base)
    - [Create a data source](#create-a-data-source)
    - [Upload documents to data source](#upload-documents-to-data-source)
    - [Sync the data source](#sync-the-data-source)
    - [Retrieve](#retrieve)
    - [Retrieve and generate](#retrieve-and-generate)
    - [Cleanup](#cleanup)

---

## Lab: Self-managed Knowledge Bases with OpenSearch Serverless

In a self-managed knowledge base you choose the embedding model and the vector store. Here the embedding model is Amazon Titan Text Embeddings V2 and the vector store is an Amazon OpenSearch Serverless `VECTORSEARCH` collection.

- The service role (`aoss_kb`) and the collection/index names come from Terraform (`terraform/project/10_iam_kb_opensearch_serverless.tf`). Run `terraform apply` first.
- The collection, its policies and the vector index are created with the AWS CLI below.
- The service role needs `aoss:APIAccessAll` (IAM) **and** must be a principal in the collection's data access policy.
- The vector index is created with a signed request to the collection endpoint (the AWS CLI cannot create indexes). This lab uses [awscurl](https://github.com/okigan/awscurl) (`pip install awscurl`).
- OpenSearch Serverless is billed per OCU-hour while the collection exists. Do the [cleanup](#cleanup) when finished.

### Setup Variable

```sh
export AWS_REGION=us-east-1
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export CALLER_ARN=$(aws sts get-caller-identity --query Arn --output text)
export BUCKET=$(terraform -chdir=terraform/project output -raw project_bucket_name)
export KB_ROLE_ARN=$(terraform -chdir=terraform/project output -raw aoss_kb_role_arn)
export AOSS_COLLECTION=$(terraform -chdir=terraform/project output -raw aoss_collection_name)
export AOSS_INDEX=$(terraform -chdir=terraform/project output -raw aoss_index_name)
export EMBED_MODEL_ARN="arn:aws:bedrock:${AWS_REGION}::foundation-model/amazon.titan-embed-text-v2:0"

mkdir -p kb/lab_opensearch_serverless
```

- If you run the CLI as an assumed role, replace `CALLER_ARN` with the IAM role ARN (not the session ARN).

---

### Create OpenSearch Serverless collection

A collection needs an encryption policy and a network policy before it is created, and a data access policy to let principals use it.

```sh
# encryption policy: AWS owned key
aws opensearchserverless create-security-policy     \
    --region "$AWS_REGION"          \
    --name "${AOSS_COLLECTION}-enc" \
    --type encryption               \
    --policy "{\"Rules\":[{\"ResourceType\":\"collection\",\"Resource\":[\"collection/${AOSS_COLLECTION}\"]}],\"AWSOwnedKey\":true}"

# network policy: public endpoint (lab only; use a VPC endpoint for private access)
aws opensearchserverless create-security-policy     \
    --region "$AWS_REGION"          \
    --name "${AOSS_COLLECTION}-net" \
    --type network                  \
    --policy "[{\"Rules\":[{\"ResourceType\":\"collection\",\"Resource\":[\"collection/${AOSS_COLLECTION}\"]},{\"ResourceType\":\"dashboard\",\"Resource\":[\"collection/${AOSS_COLLECTION}\"]}],\"AllowFromPublic\":true}]"

# data access policy: the KB service role (reads/writes the index) and you (create the index)
cat > kb/lab_opensearch_serverless/data-access-policy.json <<EOF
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

aws opensearchserverless create-access-policy       \
    --region "$AWS_REGION"          \
    --name "${AOSS_COLLECTION}-access"  \
    --type data                     \
    --policy file://kb/lab_opensearch_serverless/data-access-policy.json

# create the collection
aws opensearchserverless create-collection  \
    --region "$AWS_REGION"          \
    --name "$AOSS_COLLECTION"       \
    --type VECTORSEARCH

# {
#     "createCollectionDetail": {
#         "id": "19i24ebc0l75f5dy80h3",
#         "name": "kb-runbooks",
#         "status": "CREATING",
#         "type": "VECTORSEARCH",
#         "arn": "arn:aws:aoss:us-east-1:099139718958:collection/19i24ebc0l75f5dy80h3",
#         "kmsKeyArn": "auto",
#         "standbyReplicas": "ENABLED",
#         "deletionProtection": "DISABLED",
#         "createdDate": 1797537925036,
#         "lastModifiedDate": 1797537925036
#     }
# }

# wait for ACTIVE (takes several minutes)
aws opensearchserverless batch-get-collection   \
    --region "$AWS_REGION"          \
    --names "$AOSS_COLLECTION"      \
    --query 'collectionDetails[0].status' --output text

# ACTIVE

export COLLECTION_ID=$(aws opensearchserverless batch-get-collection    \
    --region "$AWS_REGION" --names "$AOSS_COLLECTION"   \
    --query 'collectionDetails[0].id' --output text)

export COLLECTION_ARN=$(aws opensearchserverless batch-get-collection   \
    --region "$AWS_REGION" --names "$AOSS_COLLECTION"   \
    --query 'collectionDetails[0].arn' --output text)

export COLLECTION_ENDPOINT=$(aws opensearchserverless batch-get-collection  \
    --region "$AWS_REGION" --names "$AOSS_COLLECTION"   \
    --query 'collectionDetails[0].collectionEndpoint' --output text)

echo "$COLLECTION_ARN"
# arn:aws:aoss:us-east-1:099139718958:collection/19i24ebc0l75f5dy80h3
echo "$COLLECTION_ENDPOINT"
# https://19i24ebc0l75f5dy80h3.us-east-1.aoss.amazonaws.com
```

---

### Create vector index

The index mapping must match the embedding model and the field names passed to the knowledge base.

| Field              | Mapping                      | Notes                                              |
| ------------------ | ---------------------------- | -------------------------------------------------- |
| `embeddings`       | `knn_vector`, dimension 1024 | Titan V2 dimension; faiss/hnsw, Euclidean (`l2`)   |
| `text`             | `text`                       | Bedrock stores the chunk text here                 |
| `bedrock-metadata` | `text`, `index: false`       | Bedrock stores source metadata here (not searched) |

```sh
cat > kb/lab_opensearch_serverless/index-mapping.json <<EOF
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
    -d @kb/lab_opensearch_serverless/index-mapping.json     \
    "${COLLECTION_ENDPOINT}/${AOSS_INDEX}"

# {"acknowledged":true,"shards_acknowledged":true,"index":"kb-runbooks-index"}
```

- The index must exist before you create the knowledge base.
- Use dimension 1024 to match the `dimensions` set on the knowledge base. The distance metric for float embeddings is Euclidean (`l2`).

---

### Create knowledge base

```sh
cat > kb/lab_opensearch_serverless/kb-config.json <<EOF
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

cat > kb/lab_opensearch_serverless/storage-config.json <<EOF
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

export KB_ID=$(aws bedrock-agent create-knowledge-base      \
    --region "$AWS_REGION"      \
    --name "my-aoss-kb"         \
    --role-arn "$KB_ROLE_ARN"   \
    --description "Self-managed knowledge base with OpenSearch Serverless"  \
    --knowledge-base-configuration file://kb/lab_opensearch_serverless/kb-config.json   \
    --storage-configuration file://kb/lab_opensearch_serverless/storage-config.json     \
    --query 'knowledgeBase.knowledgeBaseId'     \
    --output text)

echo "$KB_ID"

aws bedrock-agent get-knowledge-base    \
    --region "$AWS_REGION"      \
    --knowledge-base-id "$KB_ID"    \
    --query 'knowledgeBase.status'  \
    --output text
# ACTIVE
```

- The field names in `fieldMapping` must match the index mapping exactly.
- If creation fails with a 403 / "unable to access the collection", the data access policy has not propagated yet, or the KB role is missing from its principals.

---

### Create a data source

```sh
cat > kb/lab_opensearch_serverless/s3-data-source-config.json <<EOF
{
    "type": "S3",
    "s3Configuration": {
        "bucketArn": "arn:aws:s3:::${BUCKET}",
        "bucketOwnerAccountId": "${ACCOUNT_ID}",
        "inclusionPrefixes": ["kb-docs/runbooks/"]
    }
}
EOF

# chunking cannot be changed after the data source is created
cat > kb/lab_opensearch_serverless/ingestion-config.json <<EOF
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

export DS_ID=$(aws bedrock-agent create-data-source     \
    --region "$AWS_REGION"      \
    --name "S3-runbooks"        \
    --knowledge-base-id "$KB_ID"    \
    --data-source-configuration file://kb/lab_opensearch_serverless/s3-data-source-config.json  \
    --vector-ingestion-configuration file://kb/lab_opensearch_serverless/ingestion-config.json  \
    --data-deletion-policy "DELETE"     \
    --query 'dataSource.dataSourceId'   \
    --output text)

echo "$DS_ID"
# IFUSXOZLQV
```

---

### Upload documents to data source

Reuse the shared sample runbooks in `kb/sample_document/`

```sh
aws s3 sync kb/sample_document/ "s3://${BUCKET}/kb-docs/runbooks/"

aws s3 ls "s3://${BUCKET}/kb-docs/runbooks/"
```

---

### Sync the data source

```sh
export JOB_ID=$(aws bedrock-agent start-ingestion-job       \
    --region "$AWS_REGION"          \
    --knowledge-base-id "$KB_ID"    \
    --data-source-id "$DS_ID"       \
    --query 'ingestionJob.ingestionJobId'   \
    --output text)

echo "$JOB_ID"
# ASKMUMVR7G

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

# confirm that documents were written to the index
awscurl --service aoss --region "$AWS_REGION"   \
    -X POST                                     \
    -H "Content-Type: application/json"         \
    -d '{"size": 1, "_source": ["text"]}'       \
    "${COLLECTION_ENDPOINT}/${AOSS_INDEX}/_search"

# {"took":77,"timed_out":false,"_shards":{"total":0,"successful":0,"skipped":0,"failed":0},"hits":{"total":{"value":7,"relation":"eq"},"max_score":1.0,"hits":[{"_index":"kb-runbooks-index","_id":"1%3A0%3ATiOmhaIBu6kBy5K7QNiw","_score":1.0,"_source":{"text":"# Runbook: High Disk Usage on Linux Hosts"}}]}}

```

---

### Retrieve

For a custom (self-managed) knowledge base, search settings go in `vectorSearchConfiguration`.

```sh
aws bedrock-agent-runtime retrieve      \
    --region "$AWS_REGION"              \
    --knowledge-base-id "$KB_ID"        \
    --retrieval-query '{"text": "How do I troubleshoot high disk usage on a Linux host?"}'          \
    --retrieval-configuration '{"vectorSearchConfiguration":{"numberOfResults":3}}'                 \
    --query 'retrievalResults[].{score:score,source:location.s3Location.uri,text:content.text}'     \
    --output json > kb/lab_opensearch_serverless/output-retrieve.json
```

With OpenSearch Serverless you can also choose the search type (`HYBRID` combines keyword and semantic search; it needs the text field to be searchable, which the mapping above provides):

```sh
aws bedrock-agent-runtime retrieve      \
    --region "$AWS_REGION"              \
    --knowledge-base-id "$KB_ID"        \
    --retrieval-query '{"text": "inode exhaustion df -i"}'  \
    --retrieval-configuration '{"vectorSearchConfiguration":{"numberOfResults":3,"overrideSearchType":"HYBRID"}}'   \
    --query 'retrievalResults[].{score:score,text:content.text}'        \
    --output json > kb/lab_opensearch_serverless/output-retrieve-hybrid.json
```

---

### Retrieve and generate

```sh
export MODEL_ID=amazon.nova-lite-v1:0

aws bedrock-agent-runtime retrieve-and-generate     \
    --region "$AWS_REGION"          \
    --input '{"text": "What should I do when the filesystem is out of inodes?"}'     \
    --retrieve-and-generate-configuration "{
        \"type\": \"KNOWLEDGE_BASE\",
        \"knowledgeBaseConfiguration\": {
            \"knowledgeBaseId\": \"${KB_ID}\",
            \"modelArn\": \"arn:aws:bedrock:${AWS_REGION}::foundation-model/${MODEL_ID}\",
            \"retrievalConfiguration\": {\"vectorSearchConfiguration\": {\"numberOfResults\": 3}}
        }
    }"  \
    --query '{answer:output.text,sources:citations[].retrievedReferences[].location.s3Location.uri}'

# {
#     "answer": "When the filesystem is out of inodes, you should first identify the directories with a huge number of small files, such as session files, mail queues, or temp files. Then, you can clean up these files by compressing or removing old rotated logs, force log rotation, or truncating a large active log without breaking the writing process. If the filesystem is out of inodes due to deleted-but-open files, you can release these files by restarting the process holding the file after confirming it is safe to restart. If the filesystem is out of inodes due to package caches, you can clean them up using the package manager's own tooling. If the filesystem is out of inodes due to database growth, you can purge old binary logs or archived WAL files using the database's own tooling, not `rm`. If the filesystem is out of inodes due to data legitimately growing, you can extend the volume by creating an EBS snapshot of the volume, increasing the volume size, growing the partition and filesystem on the host.",
#     "sources": [
#         "s3://aws-bedrock-note-dev-us-east-1/kb-docs/runbooks/runbook-high-disk-usage.md",
#         "s3://aws-bedrock-note-dev-us-east-1/kb-docs/runbooks/runbook-high-disk-usage.md",
#         "s3://aws-bedrock-note-dev-us-east-1/kb-docs/runbooks/runbook-high-disk-usage.md",
#         "s3://aws-bedrock-note-dev-us-east-1/kb-docs/runbooks/runbook-high-disk-usage.md",
#         "s3://aws-bedrock-note-dev-us-east-1/kb-docs/runbooks/runbook-high-disk-usage.md",
#         "s3://aws-bedrock-note-dev-us-east-1/kb-docs/runbooks/runbook-high-disk-usage.md"
#     ]
# }
```

- The caller (not the KB service role) needs `bedrock:Retrieve`, `bedrock:RetrieveAndGenerate` and `bedrock:InvokeModel` on the generation model.

---

### Cleanup

OpenSearch Serverless is billed while the collection exists, so delete it when you are done.

```sh
aws bedrock-agent delete-data-source --region "$AWS_REGION" --knowledge-base-id "$KB_ID" --data-source-id "$DS_ID"

aws bedrock-agent delete-knowledge-base --region "$AWS_REGION" --knowledge-base-id "$KB_ID"

# deleting the knowledge base does not delete the vector store
aws opensearchserverless delete-collection --region "$AWS_REGION" --id "$COLLECTION_ID"

# policies (after the collection is deleted)
aws opensearchserverless delete-access-policy   --region "$AWS_REGION" --name "${AOSS_COLLECTION}-access" --type data
aws opensearchserverless delete-security-policy --region "$AWS_REGION" --name "${AOSS_COLLECTION}-net"    --type network
aws opensearchserverless delete-security-policy --region "$AWS_REGION" --name "${AOSS_COLLECTION}-enc"    --type encryption
```
