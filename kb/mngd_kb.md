# Bedrock Managed Knowledge Bases

[Back](../README.md)

- [Bedrock Managed Knowledge Bases](#bedrock-managed-knowledge-bases)
  - [Lab: Managed Knowledge Base with managed embedding model](#lab-managed-knowledge-base-with-managed-embedding-model)
    - [Setup Variable](#setup-variable)
    - [Create the knowledge base](#create-the-knowledge-base)
    - [Create a data source](#create-a-data-source)
    - [Upload documents to data source](#upload-documents-to-data-source)
    - [Sync the data source](#sync-the-data-source)
    - [Cleanup](#cleanup)

---

## Lab: Managed Knowledge Base with managed embedding model

### Setup Variable

```sh
export AWS_REGION=us-east-1
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export BUCKET=$(terraform -chdir=terraform/project output -raw project_bucket_name)
export KB_ROLE_ARN=$(terraform -chdir=terraform/project output -raw kb_role_arn)
```

---

### Create the knowledge base

```sh
cat > kb/lab_managed_kb/kb-config.json <<EOF
{
    "type": "MANAGED",
    "managedKnowledgeBaseConfiguration": {
        "embeddingModelType": "MANAGED"
    }
}
EOF

export KB_ID=$(aws bedrock-agent create-knowledge-base      \
    --region "$AWS_REGION"      \
    --name "my-managed-kb"      \
    --role-arn "$KB_ROLE_ARN"   \
    --description "My managed knowledge base"   \
    --knowledge-base-configuration file://kb/lab_managed_kb/kb-config.json      \
    --query 'knowledgeBase.knowledgeBaseId'     \
    --output text)

echo "$KB_ID"

# creation takes about 2-5 minutes; wait for ACTIVE
aws bedrock-agent get-knowledge-base    \
    --region "$AWS_REGION"      \
    --knowledge-base-id "$KB_ID"    \
    --query 'knowledgeBase.status'  \
    --output text
```

- The embedding model type cannot be changed after creation.
- With `MANAGED`, do not set `embeddingModelArn` or `embeddingModelConfiguration`.

---

### Create a data source

```sh
cat > kb/lab_managed_kb/s3-connector-config.json <<EOF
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

export DS_ID=$(aws bedrock-agent create-data-source     \
    --region "$AWS_REGION"      \
    --name "S3-connector"       \
    --description "S3 data source connector for Amazon Bedrock to use content in S3"    \
    --knowledge-base-id "$KB_ID"    \
    --data-source-configuration file://kb/lab_managed_kb/s3-connector-config.json       \
    --data-deletion-policy "DELETE"     \
    --vector-ingestion-configuration '{"parsingConfiguration":{"parsingStrategy":"SMART_PARSING"}}'     \
    --query 'dataSource.dataSourceId'   \
    --output text)

echo "$DS_ID"
```

---

### Upload documents to data source

```sh
# upload the shared sample runbooks (kb/sample_document) to the project bucket
aws s3 sync kb/sample_document/ "s3://${BUCKET}/kb-docs/runbooks/"

# verify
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

aws bedrock-agent get-ingestion-job     \
  --region "$AWS_REGION"          \
  --knowledge-base-id "$KB_ID"    \
  --data-source-id "$DS_ID"       \
  --ingestion-job-id "$JOB_ID"    \
  --query 'ingestionJob.{status:status,stats:statistics}'

```

- Query with the `Retrieve` API using `managedSearchConfiguration` in `retrievalConfiguration` (`vectorSearchConfiguration` applies only to custom knowledge bases).

---

### Cleanup

```sh
aws bedrock-agent delete-data-source --region "$AWS_REGION" --knowledge-base-id "$KB_ID" --data-source-id "$DS_ID"

aws bedrock-agent delete-knowledge-base --region "$AWS_REGION" --knowledge-base-id "$KB_ID"
```
