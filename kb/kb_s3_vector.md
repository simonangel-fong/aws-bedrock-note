# Bedrock Self-managed Knowledge Bases - S3 Vectors

[Back](../README.md)

- [Bedrock Self-managed Knowledge Bases - S3 Vectors](#bedrock-self-managed-knowledge-bases---s3-vectors)
  - [Lab: Self-managed Knowledge Bases with S3 Vectors](#lab-self-managed-knowledge-bases-with-s3-vectors)
    - [Setup Variable](#setup-variable)
    - [Create S3 vector bucket and index](#create-s3-vector-bucket-and-index)
    - [Create knowledge base for S3 vector bucket](#create-knowledge-base-for-s3-vector-bucket)
    - [Create a data source](#create-a-data-source)
    - [Upload documents to data source](#upload-documents-to-data-source)
    - [Sync the data source](#sync-the-data-source)
    - [Retrieve](#retrieve)
    - [Retrieve and generate](#retrieve-and-generate)
    - [Cleanup](#cleanup)

---

## Lab: Self-managed Knowledge Bases with S3 Vectors

In a self-managed knowledge base you choose the embedding model and the vector store. Here the embedding model is Amazon Titan Text Embeddings V2 and the vector store is Amazon S3 Vectors.

- The service role (`s3_vectors_kb`) and the vector bucket/index names come from Terraform (`terraform/project/09_iam_kb_s3_vectors.tf`).
- The vector bucket and index are created with the AWS CLI below.
- The index dimension must match the embedding model dimension (1024 for Titan V2 here).
- S3 Vectors supports float32 embeddings only (no binary).

### Setup Variable

```sh
export AWS_REGION=us-east-1
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export BUCKET=$(terraform -chdir=terraform/project output -raw project_bucket_name)
export KB_ROLE_ARN=$(terraform -chdir=terraform/project output -raw s3_vectors_kb_role_arn)
export VECTOR_BUCKET=$(terraform -chdir=terraform/project output -raw vector_bucket_name)
export VECTOR_INDEX=$(terraform -chdir=terraform/project output -raw vector_index_name)
export EMBED_MODEL_ARN="arn:aws:bedrock:${AWS_REGION}::foundation-model/amazon.titan-embed-text-v2:0"
```

---

### Create S3 vector bucket and index

```sh
aws s3vectors create-vector-bucket  \
    --region "$AWS_REGION"          \
    --vector-bucket-name "$VECTOR_BUCKET"

# {
#     "vectorBucketArn": "arn:aws:s3vectors:us-east-1:099139718958:bucket/bedrock-note-dev-vectors-us-east-1"
# }

# dimension must match the embedding model (Titan Text Embeddings V2: 1024)
# Bedrock stores the chunk text and its metadata as non-filterable metadata
aws s3vectors create-index          \
    --region "$AWS_REGION"          \
    --vector-bucket-name "$VECTOR_BUCKET"   \
    --index-name "$VECTOR_INDEX"    \
    --data-type float32             \
    --dimension 1024                \
    --distance-metric cosine        \
    --metadata-configuration '{"nonFilterableMetadataKeys":["AMAZON_BEDROCK_TEXT","AMAZON_BEDROCK_METADATA"]}'

# {
#     "indexArn": "arn:aws:s3vectors:us-east-1:099139718958:bucket/bedrock-note-dev-vectors-us-east-1/index/kb-runbooks"
# }

# get the ARNs
export VECTOR_BUCKET_ARN=$(aws s3vectors get-vector-bucket  \
    --region "$AWS_REGION"          \
    --vector-bucket-name "$VECTOR_BUCKET"   \
    --query 'vectorBucket.vectorBucketArn' --output text)

export VECTOR_INDEX_ARN=$(aws s3vectors get-index   \
    --region "$AWS_REGION"          \
    --vector-bucket-name "$VECTOR_BUCKET"   \
    --index-name "$VECTOR_INDEX"    \
    --query 'index.indexArn' --output text)

echo "$VECTOR_BUCKET_ARN"
echo "$VECTOR_INDEX_ARN"
```

- The service role policy is scoped to `bucket/<VECTOR_BUCKET>/index/<VECTOR_INDEX>`, so the CLI names must match the Terraform outputs.

---

### Create knowledge base for S3 vector bucket

```sh
mkdir -p kb/lab_s3_vector

cat > kb/lab_s3_vector/kb-config.json <<EOF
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

cat > kb/lab_s3_vector/storage-config.json <<EOF
{
    "type": "S3_VECTORS",
    "s3VectorsConfiguration": {
        "indexArn": "${VECTOR_INDEX_ARN}"
    }
}
EOF

export KB_ID=$(aws bedrock-agent create-knowledge-base      \
    --region "$AWS_REGION"      \
    --name "my-s3-vector-kb"    \
    --role-arn "$KB_ROLE_ARN"   \
    --description "Self-managed knowledge base with S3 Vectors"     \
    --knowledge-base-configuration file://kb/lab_s3_vector/kb-config.json   \
    --storage-configuration file://kb/lab_s3_vector/storage-config.json     \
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

- Pass either `indexArn` alone, or `vectorBucketArn` plus `indexName`; passing both `indexArn` and `indexName` fails validation.

---

### Create a data source

```sh
cat > kb/lab_s3_vector/s3-data-source-config.json <<EOF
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
cat > kb/lab_s3_vector/ingestion-config.json <<EOF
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
    --data-source-configuration file://kb/lab_s3_vector/s3-data-source-config.json  \
    --vector-ingestion-configuration file://kb/lab_s3_vector/ingestion-config.json  \
    --data-deletion-policy "DELETE"     \
    --query 'dataSource.dataSourceId'   \
    --output text)

echo "$DS_ID"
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

# confirm that vectors were written to the index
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

- If the job fails with a metadata size error, reduce `maxTokens` or avoid hierarchical chunking; each vector allows limited metadata (the chunk text is stored as metadata).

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
    --output json > kb/lab_s3_vector/output-retrieve.json
```

---

### Retrieve and generate

Unlike managed knowledge bases, `RetrieveAndGenerate` works with a self-managed knowledge base.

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
#     "answer": "When the filesystem is out of inodes, you should first identify the directories with a huge number of small files, such as session files, mail queues, or temp files. Then, you can clean up these files or move them to another filesystem to free up inodes. Additionally, you can consider extending the volume or resizing the filesystem to increase the number of available inodes. It's important to note that deleting database data files directly is not recommended, and you should contact the database owner before removing anything under the data directory.",
#     "sources": [
#         "s3://aws-bedrock-note-dev-us-east-1/kb-docs/runbooks/runbook-high-disk-usage.md",
#         "s3://aws-bedrock-note-dev-us-east-1/kb-docs/runbooks/runbook-high-disk-usage.md",
#         "s3://aws-bedrock-note-dev-us-east-1/kb-docs/runbooks/runbook-high-disk-usage.md"
#     ]
# }

```

- The caller (not the KB service role) needs `bedrock:Retrieve`, `bedrock:RetrieveAndGenerate` and `bedrock:InvokeModel` on the generation model.
- If your account requires an inference profile for the model, use its ARN as `modelArn` instead.

---

### Cleanup

```sh
aws bedrock-agent delete-data-source --region "$AWS_REGION" --knowledge-base-id "$KB_ID" --data-source-id "$DS_ID"

aws bedrock-agent delete-knowledge-base --region "$AWS_REGION" --knowledge-base-id "$KB_ID"

# deleting the knowledge base does not delete the vector store
aws s3vectors delete-index --region "$AWS_REGION" --vector-bucket-name "$VECTOR_BUCKET" --index-name "$VECTOR_INDEX"

aws s3vectors delete-vector-bucket --region "$AWS_REGION" --vector-bucket-name "$VECTOR_BUCKET"
```

---
