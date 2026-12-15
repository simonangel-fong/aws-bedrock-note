"""Simple DevOps Q&A chatbox using a Bedrock managed prompt + Converse API."""
import os
import boto3

REGION = os.getenv("AWS_REGION", "us-east-1")
PROMPT_ARN = os.environ["PROMPT_ARN"]  # Prompt ARN with version
TOPIC = os.getenv("TOPIC", "DevOps")
MAX_WORDS = os.getenv("MAX_WORDS", "120")

client = boto3.client("bedrock-runtime", region_name=REGION)


def ask(question: str) -> str:
    resp = client.converse(
        # system prompt with inference params and model
        modelId=PROMPT_ARN,
        promptVariables={
            "topic": {"text": TOPIC},
            "max_words": {"text": MAX_WORDS},
            "question": {"text": question},
        },
    )
    parts = resp["output"]["message"]["content"]
    return "".join(p["text"] for p in parts if "text" in p)


def main():
    print("DevOps assistant (type 'exit' to quit)")
    
    # converse loop
    while True:
        q = input("\nYou: ").strip()
        if q.lower() in {"exit", "quit"}:
            break
        if not q:
            continue
        try:
            print(f"\nBot: {ask(q)}")
        except Exception as e:
            print(f"\n[error] {e}")


if __name__ == "__main__":
    main()
