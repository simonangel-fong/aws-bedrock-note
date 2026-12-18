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

### Cleanup

```sh
# knowledge base
aws bedrock-agent delete-data-source --region $AWS_REGION --knowledge-base-id $KB_ID --data-source-id $DS_ID
aws bedrock-agent delete-knowledge-base --region $AWS_REGION --knowledge-base-id $KB_ID
```
