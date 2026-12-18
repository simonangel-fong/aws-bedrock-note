"""Build a "bring your own inference responses" dataset for a retrieve-only RAG evaluation job.

For every prompt in the input dataset this script calls the Bedrock Retrieve API on a
managed knowledge base and stores the retrieved passages in the dataset, so the
evaluation job only has to judge them (it never calls the knowledge base itself).

usage:
    python3 build_byoir_dataset.py <kb-id> <input.jsonl> <output.jsonl> [rag-source-name] [number-of-results]
"""

import json
import sys

import boto3

REGION = "us-east-1"


def main() -> None:
    kb_id, src, dst = sys.argv[1:4]
    source_name = sys.argv[4] if len(sys.argv) > 4 else "managed-kb"
    max_results = int(sys.argv[5]) if len(sys.argv) > 5 else 3

    client = boto3.client("bedrock-agent-runtime", region_name=REGION)
    count = 0

    with open(src, encoding="utf-8") as fin, open(dst, "w", encoding="utf-8", newline="\n") as fout:
        for line in fin:
            if not line.strip():
                continue
            record = json.loads(line)
            turn = record["conversationTurns"][0]
            question = turn["prompt"]["content"][0]["text"]

            # Retrieve on a managed KB: hybrid search + managed reranking by default.
            resp = client.retrieve(
                knowledgeBaseId=kb_id,
                retrievalQuery={"text": question},
            )

            # a managed KB returns more passages than needed; keep the top results
            passages = []
            for i, item in enumerate(resp["retrievalResults"][:max_results], start=1):
                passages.append({"name": f"passage-{i}", "content": {"text": item["content"]["text"]}})

            turn["output"] = {
                "knowledgeBaseIdentifier": source_name,
                "retrievedResults": {"retrievalResults": passages},
            }
            fout.write(json.dumps(record, ensure_ascii=False) + "\n")
            count += 1
            print(f"{count}: {len(passages)} passages  {question[:60]}")

    print(f"wrote {count} records to {dst}")


if __name__ == "__main__":
    main()
