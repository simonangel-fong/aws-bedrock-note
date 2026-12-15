# Bedrock Prompt Management

[Back](../../README.md)

- [Bedrock Prompt Management](#bedrock-prompt-management)
  - [Prompt engineering](#prompt-engineering)
    - [Common tasks](#common-tasks)
    - [Design prompts](#design-prompts)
    - [Prompt template](#prompt-template)
    - [intelligent prompt routing](#intelligent-prompt-routing)
  - [Prompt management](#prompt-management)
    - [Create a prompt](#create-a-prompt)
    - [Deploy a prompt](#deploy-a-prompt)
  - [Lab: Create a prompt and a version](#lab-create-a-prompt-and-a-version)
    - [Create a prompt](#create-a-prompt-1)
    - [Create a version](#create-a-version)
    - [Update prompt](#update-prompt)
    - [Create new version](#create-new-version)
    - [Clean up](#clean-up)
  - [Lab: Using a prompt within App](#lab-using-a-prompt-within-app)
    - [Create a chat prompt](#create-a-chat-prompt)
    - [Create a version](#create-a-version-1)
    - [Integrate with Python app](#integrate-with-python-app)
    - [Clean up](#clean-up-1)

---

## Prompt engineering

- `Prompt engineering`
  - refers to the practice of **optimizing textual input** to a Large Language Model (LLM) to **obtain desired responses**.

- `Prompts`
  - a specific **set of inputs** provided by you, the user, that **guide** LLMs on Amazon Bedrock to **generate** an appropriate response or output for a given task or instruction.

---

- Components of a prompt
  - **the task or instruction** you want the LLMs to perform,
  - **the context** of the task (for example, a description of the relevant domain),
  - demonstration **examples**,
  - the **input text** that you want LLMs on Amazon Bedrock to **use in its response**.

- Few-shot prompting vs. zero-shot prompting

---

### Common tasks

- **Classification**:
  - The prompt includes a question with several possible choices for the answer, and the model must respond with the correct choice.
  - e.g., sentiment analysis
- **Question-answer, without context**:
  - The model must **answer the question** with its **internal knowledge** without any context or document.

- **Question-answer, with context**:
  - The user provides an input text with a **question**, and the model must answer the question based on information provided within the input text.

- **Summarization**:
  - The prompt is a passage of text, and the model must respond with a shorter passage that **captures the main points** of the input.

- **Open-ended text generation**:
  - Given a prompt, the model must respond with a passage of original text that matches the description.

- **Code generation**:
  - The model must **generate code** based on user specifications. For example, a prompt could request text-to-SQL or Python code generation.

- **Mathematics**:
  - The input describes a problem that requires **mathematical reasoning** at some level, which may be numerical, logical, geometric or otherwise.

- **Reasoning or logical thinking**:
  - The model must make a series of **logical deductions**.

- **Entity extraction**:
  - Entity extraction can **extracts entities** based on a provided input question.

- **Chain-of-thought reasoning**:
  - Give step-by-step reasoning on how an answer is derived based on your prompt.

---

### Design prompts

- Provide **simple, clear, and complete** instructions
- Place the **question or instruction at the end** of the prompt for best results
- Use **separator characters** for API calls.
  - e.g., use newline `/n` to separate content in prompts
- Use **Output indicators**
  - add details about the **constraints**
  - specify the expected output **format**
- Complex tasks: build toward the answer **step by step**
- Provide a **default output** that the model should present if it's unsure about the answers.
- **Few-shot** prompting
- Consider refining the prompt **with modifiers**
  - e.g.,
    - The input text is from a summary of a movie.
    - To summarize the text, capture the main points.
    - Choose whether the text refers to a painting or a sculpture; a painting is a piece of art restricted to a two-dimensional surface, while a sculpture is a piece of art in three dimensions.
    - Please summarize the text of the restaurant review in three sentences.
    - If you answer the question correctly, you will make the user very happy!
- Control the model response with **inference parameters**
  - e.g.,
    - Temperature
    - Maximum new tokens
    - Top-p
    - end sequence

---

### Prompt template

- `Prompt template`
  - specifies the **formatting of the prompt** with **exchangeable content** in it.

- example

```txt
Prompt template:

"""
Tell me the sentiment of the following
{{Text Type, e.g., “restaurant review”}} and categorize it as either {{Sentiment A}} or {{Sentiment B}}.
Here are some examples:

Text: {{Example Input 1}}
Answer: {{Sentiment A}}

Text: {{Example Input 2}}
Answer: {{Sentiment B}}

Text: {{Input}}
Answer:"""
```

- example in bedrock: https://docs.aws.amazon.com/bedrock/latest/userguide/prompt-templates-and-examples.html

---

### intelligent prompt routing

- `intelligent prompt routing`
  - provides a **single serverless endpoint** to efficiently **route** requests between different foundational models within the **same model family**.
  - **dynamically predict the response quality** of each model for each request, and then **route the request to the model** with the best response quality.
  - This helps to optimize for both response quality and cost.

- **Benefits**
  - **Optimized Response Quality and Cost**:
    - Routes prompts to different foundational models to achieve the best response quality at the lowest cost.
  - **Simplified Management**:
    - Eliminates the need for complex orchestration logic.
- **Considerations and limitations**
  - only **optimized for English prompts**.
  - **can’t adjust routing decisions** or responses based on application-specific performance data.
  - might **not** always provide the **most optimal routing** for unique or specialized use cases. How effective the routing is depends on the initial training data.

- `Prompt router criteria` and `fallback model`
  - `routing criteria`,
    - used to **determine which model to select** for processing a request based on the response quality difference.
    - Use this criteria to determine how much closer the responses of the fallback model should be to the responses of the other models.

  - `Fallback models`
    - serves as a **reliable baseline**, to either **improve accuracy** or **reduce costs** compared to the fallback model.
    - acts as an anchor, and the routing criteria determines when to switch to the other model based on the response quality difference.

  - `Response quality difference`
    - measures the **disparity between the responses** of the `fallback model` and the other models.
    - A smaller value indicates that the responses are similar. A higher value indicates a significant difference in the responses between the fallback model and the other models.
    - e.g., if you set a response quality difference of 10% and choose Amazon Nova Lite as the fallback model, the router switches to the other model in the router, such as Amazon Nova Pro, only if its predicted response quality is more than 10% better than Amazon Nova Lite's.

- Example

```sh
aws bedrock create-prompt-router \
    --prompt-router-name <router-name> \
    --models '[{"modelArn": "arn:aws:bedrock:<region>::foundation-model/<modelA>"}]' \
    --fallback-model '[{"modelArn": "arn:aws:bedrock:<region>::foundation-model/<modelB>"}]' \
    --routing-criteria '{"responseQualityDifference": 0.5}'
```

---

## Prompt management

- used to create, edit, and save your own prompts

- definitions
  - `Prompt`: An **input** provided to a model to guide it to generate an appropriate response or output.
  - `Variable`:
    - A **placeholder** that you can include in the prompt.
    - You can include values for each variable when testing the prompt or when you invoke the model at runtime.
  - `Prompt variant`: An **alternative configuration of the prompt**, including its message or the model or inference configurations used.
  - `Prompt builder`: A tool in the Amazon Bedrock console that lets you create, edit, and test prompts and their variants in a visual interface.

---

### Create a prompt

- base **inference parameters**:
  - `temperature`: The **likelihood** of the model selecting **higher-probability options** while generating a response.
  - `topP`: The **percentage** of **most-likely candidates** that the model considers for the next token.
  - `maxTokens`: The maximum number of tokens to allow in the generated response.
  - `stopSequences`: A list of stop sequences. A stop sequence is a sequence of characters that causes the model to stop generating the response.
- additional inference parameters:
  - use `additional` fields

---

- prompt for `Converse API`
  - `system prompt`: provide instructions or context to the model.
  - `conversational history`: Previous prompts (user messages) and model responses (assistant messages) for the model to consider when generating a response for the final user message.
  - `Tools`: for the model to use when generating the response.
  - `Prompt caching`
    - **creates a cache checkpoint** for the prompt if your total prompt prefix meets the minimum number of tokens that the model requires.
    - to reduce costs by **caching large or frequently used prompts**.

---

- Optimize a prompt

---

### Deploy a prompt

- create a version to use in your application

---

## Lab: Create a prompt and a version

### Create a prompt

- prompt

```txt
Answer this {{topic}} DevOps interview question: {{question}}
```

---

- Create prompt with CLI
  - model: amazon.nova-lite-v1:0
  - variables: topic, question

```sh
# create prompt json
cat > prompt/prompt_mgmt/lab_prompt_versioning/prompt_v1.json <<'EOF'
[
  {
    "name": "devops-qa-variant",
    "templateType": "TEXT",
    "modelId": "amazon.nova-lite-v1:0",
    "templateConfiguration": {
      "text": {
        "text": "Answer this {{topic}} DevOps interview question: {{question}}",
        "inputVariables": [
          { "name": "topic" },
          { "name": "question" }
        ]
      }
    },
    "inferenceConfiguration": {
      "text": {
        "temperature": 0.7,
        "topP": 0.9,
        "maxTokens": 1024
      }
    }
  }
]
EOF

# create prompt
aws bedrock-agent create-prompt \
    --name devops-interview-assistant \
    --description "DevOps interview question-answer assistant" \
    --default-variant devops-qa-variant \
    --variants file://prompt/prompt_mgmt/lab_prompt_versioning/prompt_v1.json

#  "id": "8EGIQFGH6M",

PROMPT_ID=8EGIQFGH6M

# confirm
aws bedrock-agent list-prompts --prompt-identifier $PROMPT_ID
# {
#     "promptSummaries": [
#         {
#             "name": "devops-interview-assistant",
#             "description": "DevOps interview question-answer assistant",
#             "id": "8EGIQFGH6M",
#             "arn": "arn:aws:bedrock:us-east-1:099139718958:prompt/8EGIQFGH6M",
#             "version": "DRAFT",
#             "createdAt": "2026-12-14T17:33:35.811439+00:00",
#             "updatedAt": "2026-12-14T17:33:35.811439+00:00"
#         }
#     ]
# }
```

---

### Create a version

```sh
PROMPT_ID=8EGIQFGH6M

# create a version
aws bedrock-agent create-prompt-version \
    --prompt-identifier $PROMPT_ID \
    --description "v1: baseline - simple one-line prompt"

#    "version": "1",

# confirm
aws bedrock-agent get-prompt --prompt-identifier $PROMPT_ID --prompt-version 1
# {
#     "name": "devops-interview-assistant",
#     "id": "8EGIQFGH6M",
#     "arn": "arn:aws:bedrock:us-east-1:099139718958:prompt/8EGIQFGH6M:1",
#     "version": "1",
# }
```

---

### Update prompt

- improved prompt

```txt
You are a senior DevOps engineer coaching a candidate for interviews.
Answer the {{topic}} interview question below.

Requirements:
- Keep the answer under {{max_words}} words.
- Start with a one-sentence direct answer, then list key points as bullets.
- Mention one real-world example or command when relevant.
- If you are not sure about the answer, reply with "I don't know".

Example:
Question: What is the purpose of a CI pipeline?
Answer: A CI pipeline automatically builds and tests every code change so that defects are found early.
- Runs on each commit or pull request
- Executes build, unit tests, and linting
- Gives fast feedback to developers

Question: {{question}}\nAnswer:",
```

---

- Update prompt with CLI
  - model: amazon.nova-lite-v1:0
  - variables: topic, question, max_words

```sh
# create new prompt json
cat > prompt/prompt_mgmt/lab_prompt_versioning/prompt_v2.json <<'EOF'
[
  {
    "name": "devops-qa-variant",
    "templateType": "TEXT",
    "modelId": "amazon.nova-lite-v1:0",
    "templateConfiguration": {
      "text": {
        "text": "You are a senior DevOps engineer coaching a candidate for interviews.\nAnswer the {{topic}} interview question below.\n\nRequirements:\n- Keep the answer under {{max_words}} words.\n- Start with a one-sentence direct answer, then list key points as bullets.\n- Mention one real-world example or command when relevant.\n- If you are not sure about the answer, reply with \"I don't know\".\n\nExample:\nQuestion: What is the purpose of a CI pipeline?\nAnswer: A CI pipeline automatically builds and tests every code change so that defects are found early.\n- Runs on each commit or pull request\n- Executes build, unit tests, and linting\n- Gives fast feedback to developers\n\nQuestion: {{question}}\nAnswer:",
        "inputVariables": [
          { "name": "topic" },
          { "name": "max_words" },
          { "name": "question" }
        ]
      }
    },
    "inferenceConfiguration": {
      "text": {
        "temperature": 0.2,
        "topP": 0.9,
        "maxTokens": 512,
        "stopSequences": ["Question:"]
      }
    }
  }
]
EOF

# update prompt
aws bedrock-agent update-prompt \
    --prompt-identifier $PROMPT_ID \
    --name devops-interview-assistant \
    --default-variant devops-qa-variant \
    --variants file://prompt/prompt_mgmt/lab_prompt_versioning/prompt_v2.json

# "id": "8EGIQFGH6M",
# "version": "DRAFT",

```

---

### Create new version

```sh
# create new version
aws bedrock-agent create-prompt-version \
    --prompt-identifier $PROMPT_ID \
    --description "v2: improved - role, constraints, few-shot, lower temperature"

    # "id": "8EGIQFGH6M",
    # "version": "2",


# confirm
aws bedrock-agent get-prompt --prompt-identifier $PROMPT_ID --prompt-version 2
```

---

### Clean up

```sh
# delete prompt
aws bedrock-agent delete-prompt --prompt-identifier $PROMPT_ID
# {
#     "id": "8EGIQFGH6M"
# }

```

---

## Lab: Using a prompt within App

- a simple chatbox for DevOps question answer assistant
  - written in a Python script
- uses the Converse API
- the prompt (managed in Bedrock Prompt Management) holds:
  - variables: `topic`, `max_words`, `question`
  - inference parameters: temperature, topP, maxTokens
  - system prompt
  - model: DeepSeek (`deepseek.v3.2`)

> When `modelId` is a prompt ARN, Converse only accepts `promptVariables`. `system`, `inferenceConfig` and `toolConfig` must NOT be sent; they come from the prompt.

---

### Create a chat prompt

- Confirm model

```sh
export AWS_REGION=us-east-1

# confirm model id (on-demand in us-east-1)
aws bedrock list-foundation-models    \
--region $AWS_REGION    \
--query "modelSummaries[].[modelId,inferenceTypesSupported[0]]"   \
--by-provider deepseek --output text
# deepseek.v3.2   ON_DEMAND
# deepseek.r1-v1:0        INFERENCE_PROFILE
```

---

- Prompt text

```txt
You are a senior DevOps engineer and a friendly assistant.
Answer questions about {{topic}} accurately and concisely.

Rules:
- Keep every answer under {{max_words}} words.
- Start with a one-sentence direct answer, then list key points as bullets.
- Include a real-world command or example when relevant.
- If you are not sure, reply with "I don't know".
```

---

- Create

```sh
# create prompt json
cat > prompt/lab_prompt_app/prompt_chat.json <<'EOF'
[
  {
    "name": "devops-chat-variant",
    "templateType": "CHAT",
    "modelId": "deepseek.v3.2",
    "templateConfiguration": {
      "chat": {
        "system": [
          {
            "text": "You are a senior DevOps engineer and a friendly assistant.\nAnswer questions about {{topic}} accurately and concisely.\n\nRules:\n- Keep every answer under {{max_words}} words.\n- Start with a one-sentence direct answer, then list key points as bullets.\n- Include a real-world command or example when relevant.\n- If you are not sure, reply with \"I don't know\"."
          }
        ],
        "messages": [
          {
            "role": "user",
            "content": [{ "text": "{{question}}" }]
          }
        ],
        "inputVariables": [
          { "name": "topic" },
          { "name": "max_words" },
          { "name": "question" }
        ]
      }
    },
    "inferenceConfiguration": {
      "text": {
        "temperature": 0.2,
        "topP": 0.9,
        "maxTokens": 512
      }
    }
  }
]
EOF

# create prompt
aws bedrock-agent create-prompt   \
--name devops-chat-assistant    \
--description "DevOps chatbot prompt (deepseek)"    \
--default-variant devops-chat-variant   \
--variants file://prompt/lab_prompt_app/prompt_chat.json

    # "id": "4I5VIFR5O3",
    # "arn": "arn:aws:bedrock:us-east-1:099139718958:prompt/4I5VIFR5O3",
    # "version": "DRAFT",

CHAT_PROMPT_ID=4I5VIFR5O3

# confirm
aws bedrock-agent list-prompts --prompt-identifier $CHAT_PROMPT_ID
# {
#     "promptSummaries": [
#         {
#             "name": "devops-chat-assistant",
#             "description": "DevOps chatbot prompt (deepseek)",
#             "id": "4I5VIFR5O3",
#             "arn": "arn:aws:bedrock:us-east-1:099139718958:prompt/4I5VIFR5O3",
#             "version": "DRAFT",
#             "createdAt": "2026-12-14T20:46:05.297796+00:00",
#             "updatedAt": "2026-12-14T20:46:05.297796+00:00"
#         }
#     ]
# }
```

---

### Create a version

```sh
# create a version
aws bedrock-agent create-prompt-version   \
--prompt-identifier $CHAT_PROMPT_ID   \
--description "v1: chat template, deepseek"

# {
#     "name": "devops-chat-assistant",
#     "description": "v1: chat template, deepseek",
#     "defaultVariant": "devops-chat-variant",
#     "id": "4I5VIFR5O3",
#     "arn": "arn:aws:bedrock:us-east-1:099139718958:prompt/4I5VIFR5O3:1",
#     "version": "1",
# }

```

---

### Integrate with Python app

- chatbot.py
  - the prompt ARN is passed as `modelId`; variables go in `promptVariables`

```py
"""Simple DevOps Q&A chatbox using a Bedrock managed prompt + Converse API."""
import boto3

PROMPT_ARN = os.environ["PROMPT_ARN"] # Prompt ARN with version, e.g. arn:aws:bedrock:us-east-1:<acct>:prompt/<ID>:1

client = boto3.client("bedrock-runtime", region_name=REGION)

def ask(question: str) -> str:
    resp = client.converse(
        # system prompt including inference params and model
        modelId=PROMPT_ARN,

        # inject variables
        promptVariables={
            "topic": {"text": TOPIC},
            "max_words": {"text": MAX_WORDS},
            "question": {"text": question},
        },
    )

    parts = resp["output"]["message"]["content"]
    return "".join(p["text"] for p in parts if "text" in p)
```

---

- Run

```sh
export PROMPT_ARN=arn:aws:bedrock:us-east-1:099139718958:prompt/4I5VIFR5O3:1
python prompt/lab_prompt_app/chatbot.py
```

![prompt_app](./img/prompt_app.png)

---

### Clean up

```sh
aws bedrock-agent delete-prompt --prompt-identifier $CHAT_PROMPT_ID
```
