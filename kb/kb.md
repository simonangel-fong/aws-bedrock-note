# Bedrock Knowledge Bases

[Back](../README.md)

- [Bedrock Knowledge Bases](#bedrock-knowledge-bases)
  - [Query a document without creating a knowledge base](#query-a-document-without-creating-a-knowledge-base)
  - [Knowledge Bases](#knowledge-bases)
    - [Managed Knowledge Base](#managed-knowledge-base)
    - [Customer-managed Knowledge Base](#customer-managed-knowledge-base)
  - [Ingestion](#ingestion)
    - [Chunking strategy](#chunking-strategy)
    - [Parsing options](#parsing-options)
    - [Including metadata](#including-metadata)
    - [Embedding Model](#embedding-model)
    - [Sync a data source](#sync-a-data-source)
  - [Retrieval](#retrieval)
  - [using custom vector store](#using-custom-vector-store)

---

## Query a document without creating a knowledge base

- can provide the document
  - from an Amazon S3 location
  - include its byte content in the request.

---

## Knowledge Bases

- `RAG`
  - a technique that uses **information from data sources** to improve the **relevancy and accuracy** of generated responses.

- `Amazon Bedrock Knowledge Bases`:
  - an AWS **Retrieval-Augmented Generation (RAG) service**
  - searches data to **find relevant information** to answer the query.

- two types
  - `Managed Knowledge Base`
  - `Customer-managed Knowledge Base`

---

- `floating-point vectors`
  - used by default
  - use 32 bits per dimension.
  - more cost
  - more precise

- `Binary vectors`
  - can be used
  - use only 1 bit per dimension
  - less cost
  - less precise

- `Multimodal data`:
  - refers to a **combination** of text and visual data.
  - **images** are embedded as `visual vectors`
  - **text** is embedded as `text vectors`,

---

### Managed Knowledge Base

- `Managed Knowledge Base`
  - Amazon Bedrock **manages the underlying data ingestion, indexing, storage, and retrieval infrastructure** so you can focus on your application and agent logic.
  - Amazon Bedrock **manages embedding, re-ranking, and reasoning with service-managed models by default**

- By default, `hybrid search` + managed `reranking`

- integrates natively with `AgentCore Gateway` so any MCP-compatible agent framework can discover and invoke your Knowledge Base as a tool without custom code.
- connects with Amazon S3, SharePoint, Confluence, Google Drive, OneDrive, Web Crawler, along with document-level permission filtering using `Access Control Lists` (except for Web Crawler) at retrieval time.

---

### Customer-managed Knowledge Base

- `Customer-managed Knowledge Base`
  - set up and manage your own RAG pipeline, including the `vector store` (such as OpenSearch Serverless, Amazon Aurora, and Amazon Neptune), and have **full control over data ingestion, parsing, indexing and storage configurations**.

- need to **setup and manage related infrastructure and configurations** such as parsing for multimodal data.

- Note that **several capabilities such as third-party connectors, document-level permissions and native AgentCore Gateway integration** are only available for `Managed Knowledge Bases`.

---

## Ingestion

- `Unstructured data`
  - data that isn't forced into a **predefined structure**.

- `ingestion`
  - converting your data into vector embeddings

- If you make **changes to a data sources**, you **must sync** the changes to ingest additions, modifications, and deletions into the knowledge base.

- `Structured data`
  - refers to **tabular data** in a format that is predefined by the data store it exists in.
  - connect through the `Amazon Redshift query engine`.
  - directly query the structured data store.
    - don't need to convert the data into vector embeddings.
    - can convert user queries into SQL queries to retrieve data
  - supported:
    - `Amazon Redshift`
    - `AWS Glue Data Catalog` (AWS Lake Formation)

---

### Chunking strategy

- `Default chunking`:
  - Splits content into text chunks of **approximately 300 tokens**.
  - The chunking process **honors sentence boundaries**, ensuring that **complete sentences are preserved** within each chunk.

---

- `Fixed-size chunking`:
  - configure the **desired chunk size** by **specifying the number of tokens per chunk**, and an `overlap percentage`, providing flexibility to align with your specific requirements.
  - You can set the maximum number of tokens that must not exceed for a chunk and the `overlap percentage` **between consecutive chunks**.

---

- `no chunking`
  - Each document is treated a single text chunk.
  - needs pre-process your documents by splitting them into separate files

---

- `Hierarchical chunking`
  - organizing information into nested structures of child and parent chunks.
  - **injection**:
    - needs to define the `parent chunk` size, `child chunk` size and the number of tokens **overlapping** between each chunk.
  - **retrieval**:
    - initially retrieves `child chunks`,
    - but replaces them with broader `parent chunks`s so as to provide the model with **more comprehensive context**.

---

- `Semantic chunking`
  - divides text into **meaningful chunks** to enhance understanding and information retrieval.
  - aims to improve retrieval accuracy by **focusing on the semantic content** rather than just syntactic structure.
  - configuration:
    - **Maximum tokens**:
      - The **maximum number of tokens** that should be included in a single chunk, while **honoring sentence boundaries**.
    - **Buffer size**:
      - defines the **number of surrounding sentences** to be added for embeddings creation.
      - For example, a buffer size of 1 results in 3 sentences (current, previous and next sentence) to be combined and embedded. This parameter can influence how much text is examined together to determine the boundaries of each chunk, impacting the granularity and coherence of the resulting chunks.
      - A **larger buffer size** might capture **more context** but can also **introduce noise**, while a **smaller buffer size** might **miss** important context but ensures **more precise** chunking.
    - **Breakpoint percentile threshold**:
      - The percentile threshold of sentence distance/dissimilarity to **draw breakpoints between sentences**.
      - A **higher threshold** requires sentences to be more distinguishable to be split into different chunks. A higher threshold results in **fewer chunks** and typically larger average chunk size.

---

- Multimodal content chunking
  - `Nova multimodal embeddings`:
    - Chunking occurs at the embedding model level.
    - You can configure audio and video **chunk duration** from 1-30 seconds (default: 5 seconds).
    - Audio chunk duration only applies to standalone audio files.
    - For video files, only the video chunk duration applies, even if the video contains audio.

  - `Bedrock Data Automation (BDA) parser`:
    - Content is first **converted to text** (transcripts and scene summaries), then **standard text chunking** strategies are applied to the converted text.

---

- Tables and figures in parsed content
  - When a document is processed as `markdown` (a .md file, content parsed by an advanced or foundation model parser, or content converted from HTML) and a page **contains a table or a figure**, Amazon Bedrock Knowledge Bases can **attach broader context** to each chunk from that page.
    - This context is the **full page text or the full table**.
  - During retrieval, a **matching chunk** is **replaced** with this **broader context**, and chunks that share the same context are returned as a single result.

- This behavior applies to every chunking strategy that sets a maximum token limit, including fixed-size chunking, default chunking, semantic chunking, and hierarchical chunking. It does not apply when you choose no chunking.

---

### Parsing options

- Text data:
  - `Amazon Bedrock default parser`
    - Only **parses text** in text files, including .txt, .md, .html, .doc/.docx, .xls/.xlsx, and .pdf files.
    - This parser doesn't incur any **usage charges**.
- Multimodal data:
  - `Amazon Bedrock Data Automation`:
    - A fully-managed service that effectively **processes multimodal **data, without the need to provide any additional prompting.
    - The **cost** of this parser depends on the **number of pages** in the document or number of **images** to be processed.
  - `Foundation models`
    - Processes multimodal data **using a foundation model**.
    - can customize the default prompt used for data extraction.
    - The **cost** of this parser depends on the **number of input and output tokens** processed by the foundation model.

---

- **Custom transformation by Lambda**
  - used to inject your own logic
  - After chunking, your Lambda function will write back **chunked files** into the **same bucket** and return references for the knowledge base for further processing.

---

### Including metadata

- ingesting CSV
  - `metadata.json` file, giving the knowledge base hints as to how to treat each column inside of your CSV.

- can also configure metadata using a **sidecar** `.metadata.json` file for **any document type** in an Amazon S3 data source.

---

- example csv

```csv
description,city,price,bedrooms
"Spacious 3-bedroom home with updated kitchen and large backyard.",Seattle,450000,3
"Modern downtown condo with floor-to-ceiling windows and city views.",Portland,325000,2
"Charming craftsman bungalow with original hardwood floors.",Austin,275000,2
```

- `contentFields`:
  - Specifies one column (description) as the **content to be chunked and embedded**.
  - Only one content field is supported.

- `fieldsToInclude`:
  - Specifies which columns (city and price) to treat as **filterable metadata**.
  - The bedrooms column is excluded because it is not listed.

- `metadataAttributes`:
  - Specifies **document-level metadata** applied to **every chunk** from this CSV.
  - In this example, source is a static attribute applied to all rows.

- **Each row** produces **one chunk**.
- For the first row,
  - sthe **chunk text** is the **description**
  - the metadata is city: "Seattle", price: "450000", and source: "property_listings_2024".
- All metadata values from CSV columns are stored as strings.

---

### Embedding Model

- `Managed embedding`
  - default
  - A service-managed embedding model is used automatically.
  - The service handles model selection, hosting, and scaling transparently.
    - don't need to select a model, configure dimensions, or manage Bedrock service limits for embedding.

- `Custom embedding`
  - provide your own Bedrock **embedding model ARN**.
  - When using a custom embedding model, you must specify the **model dimensions** (1024) and **float32 embedding data type**.
- `Custom multimodal embedding`
  - provide the ARN of a **multimodal embedding model**, which natively processes image, audio, and video files in addition to text.
  - Currently, TwelveLabs Marengo Embed 3.0 (twelvelabs.marengo-embed-3-0-v1:0) is the only supported multimodal embedding model. This option requires a multimodal storage destination.

---

### Sync a data source

- Ingest or sync data to convert the **raw data** in your data source into **vector embeddings**.
- Each time you **add, modify, or remove files** from your data source, you **must sync** the data source so that it is **re-indexed** to the knowledge base.
- Syncing is **incremental**, so Amazon Bedrock **only processes** added, modified, or deleted **documents since the last sync**.

- Set a sync schedule for a data source
  - **On-demand**:
    - default
    - only when you manually start a sync
  - **Daily**:
    - Content syncs **once daily** at an automatically scheduled time, which might vary.
  - **Weekly**
    - Content syncs **once weekly**, on a day of the week that you specify, at an automatically scheduled time.
  - **Monthly**
    - Content syncs **once monthly**, on a day of the month that you specify, at an automatically scheduled time. Choose a specific day from 1 to 28, or choose the end of the month.

- example

```json
"syncSchedule": {
    "weekly": {
        "dayOfWeek": "MONDAY"
    }
}
```

---

## Retrieval

- API
  - `Retrieve`:
    - **Retrieves the source chunks or images** from your data that are most relevant to the query and returns them in the **response as an array**.
    - Manamanaged knowledge base:
      - always `hybrid (keyword + semantic)`;
      - **Reranking** is on by default
  - `RetrieveAndGenerate`
    - Joins `Retrieve` with the `InvokeModel` operation in Amazon Bedrock to retrieve the source chunks from your data that are most relevant to the query and **generate a natural language response**.
    - Includes citations to specific source chunks from the data.
  - `GenerateQuery`:
    - Converts natural language user queries into queries that are in a form suitable for the **structured data store**.
  - `AgenticRetrieveStream`
    - Uses a foundation model to **decompose complex queries into sub-queries, iteratively retrieves relevant information** from your knowledge bases, and evaluates whether the results are sufficient.
    - Returns **deduplicated source chunks** along with **trace events** for observability.

---

## using custom vector store

- `vector store`
  - store the vector representation of the data
- KB supports:
  - `OpenSearch Serverless`: support binary vector
  - `Amazon OpenSearch Managed clusters`: support binary vector
  - `Amazon S3 Vectors`: cost-effective vector storage
  - `Amazon Aurora(RDS)`
  - `Neptune Analytics graphs`
  - `Pinecone`
  - `Redis Enterprise Cloud`
  - `MongoDB Atlas`

---
