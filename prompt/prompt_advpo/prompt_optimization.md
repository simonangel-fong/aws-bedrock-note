# Bedrock Prompt: Optimization

[Back](../../README.md)

- [Bedrock Prompt: Optimization](#bedrock-prompt-optimization)
  - [Prompt Optimization](#prompt-optimization)
  - [Advanced Prompt Optimization (AdvPO)](#advanced-prompt-optimization-advpo)
    - [Input Dataset](#input-dataset)
    - [selective optimization](#selective-optimization)
    - [Shorten prompts](#shorten-prompts)
    - [Evaluation methods](#evaluation-methods)
    - [Output location](#output-location)
  - [Lab: Advanced Prompt Optimization - Default evaluation](#lab-advanced-prompt-optimization---default-evaluation)
    - [Design](#design)
    - [Input dataset](#input-dataset-1)
    - [Upload dataset](#upload-dataset)
    - [Create job](#create-job)
    - [Check job](#check-job)
    - [Read results](#read-results)
    - [Optimized Prompt](#optimized-prompt)
    - [Clean up](#clean-up)

---

## Prompt Optimization

- Amazon Bedrock provides 2 prompt optimization options.
  - `Simple optimization`:
    - performs a fast, heuristic rewrite of **a single short prompt** for **one model**.
    - Use case: **Basic single-prompt rewrite** for short prompts
    - Best for: Short prompts (approximately 1k tokens or less)
  - `Advanced Prompt Optimization (AdvPO)`
    - allows you to optimize your prompts for **any model** on Bedrock while comparing your original prompts to optimized prompts **across up to 5 models simultaneously**.
    - Use case: Flexible, **iterative optimization** where your evaluation steers the prompt rewriting, for model migration and performance tuning
    - Best for: Prompt templates of any length that fits in the model's context window

---

## Advanced Prompt Optimization (AdvPO)

- Both the **dataset** and the **metric/lambda code** shape the optimization quality.
  - The system uses your **dataset to test prompt candidates**, and reads your **metric code** (source text and docstrings) to understand what "good" means and to diagnose where prompts fail.

- At the **end of the optimization job**, you receive:
  - Your **prompt templates** before and after optimization
  - **Evaluation scores** for each evaluation sample
  - Average and median **latency** and average and median time to first token (TTFT) for each model, in seconds
  - If **prompt shortening** is enabled: the compression ratio and the original and optimized token counts

---

### Input Dataset

- input file `JSONL` format: one JSON object per line.

- `prompt template` can have one of the following formats:
  - `String template`:
    - `promptTemplate`:
    - a string with `{{variableName}}` placeholders.
    - Each evaluation sample provides values for the placeholders in `inputVariables`.
  - `Structured template`:
    - `promptTemplate`
    - a JSON object in the format of the `Converse API` (system and toolConfig) or the `Responses API` (instructions, tools, and tool_choice).
    - Each evaluation sample provides a conversation in messages or input.
    - Use a structured template to optimize a system prompt and the descriptions of your tools.

- input dataset example: https://docs.aws.amazon.com/bedrock/latest/userguide/advanced-prompt-optimization-input.html

- structured promptTemplate example: https://docs.aws.amazon.com/bedrock/latest/userguide/advanced-prompt-optimization-structured.html

---

### selective optimization

- **By default**, `Advanced Prompt Optimization` **rewrites any part** of your entire prompt template end-to-end.
- `selective optimization`
  - you **control exactly which sections of your prompt** the optimizer can modify.
  - Use when your **prompt is large or complex** and some sections are already well-tuned. This lets you improve only the parts that still need work.

- Syntax:
  - `<advpo:optimize>...</advpo:optimize>`:
    - Marks a section as the **focus area for optimization**.
    - The optimizer **rewrites content** inside these tags.

  - `<advpo:exclude>...</advpo:exclude>`:
    - Marks a section **as frozen**.
    - The optimizer does **not modify content** inside these tags under any circumstances.

---

### Shorten prompts

- **By default**, `Advanced Prompt Optimization` optimizes your prompt for **quality only**.
  - There is **no constraint on prompt length**.
  - An optimized prompt can be **longer than** the original.
    - A longer prompt increases input token costs and can increase `time to first token (TTFT)`.
- If you are **cost-sensitive** or **latency-constrained**, you can **enable** `prompt shortening`.
  - When enabled, the optimizer looks for a prompt that is **shorter than** your original and **scores at least as high** on your evaluation.

- **Enable** prompt shortening

```json
  "optimizationConfig": {
    "shortenPrompt": true
  },
```

- Return logic
  - meets both of the following conditions:
    - It is **shorter** than the original prompt.
    - It **scores at least as high** as the original prompt on your evaluation.
  - If the optimized prompt **fails** either condition, the **original** prompt is returned instead and `compressionRatio` is **1.0**.

- `compression ratio` is defined as:
  - compressionRatio = optimizedTokenCount / originalTokenCount
  - Token counts are measured on the `prompt template`, not on the rendered prompts with variable values substituted.s

- Every `<advpo:optimize>` section is eligible for shortening.

---

### Evaluation methods

- `Steering criteria`
  - short natural language descriptors that **guide the optimization direction**.
  - example: `"steeringCriteria": ["PROFESSIONAL", "CONCISE"]`
  - Limit: Up to 5 per prompt template.

---

- **Default evaluation**
  - Omit all optional evaluation fields
  - uses a **built-in generic** `LLM-as-judge` powered by `Anthropic Claude Sonnet 4.6`
  - evaluates 3 default criteria:
    - Answer **Accuracy**,
    - Answer **Completeness**,
    - Expression **Quality**.
  - Input:
    - prompt,
    - target model's answer,
    - a reference answer,
    - judge scores each dimension.

- **Custom LLM-as-a-judge**
  - Provide a **full rubric with a grading scale** that you define.
  - Your **custom judge prompt** is **merged with** the ser**vice's system judge promp**t and given stronger weighting.
  - define:
    - `"customLLMJConfig": {"customLLMJPrompt": "...", "customLLMJModelId": "..."}`
    - `"customEvaluationMetricLabel": "My Metric"`

- **Custom Lambda evaluator**
  - Bring your own scoring function as an Lambda function.

---

### Output location

- After a job completes, results are written to your output S3 path:
  - `output-s3-uri/job-id/advanced_prompt_optimization_results.jsonl`
  - The job ID is the last segment of the job ARN.

- Interpreting scores
  - Scores are normalized;
  - higher is better.
- compression ratio for prompt shortening:
  - a lower number means a shorter prompt.

---

## Lab: Advanced Prompt Optimization - Default evaluation

### Design

- goal: optimize the DevOps assistant prompt and make it **shorter** without losing quality
- keep it simple:
  - **1 template** (the DevOps Q&A prompt, one variable `{{question}}`)
  - **1 model**: `deepseek.v3.2` (same model as the app lab)
  - **default evaluation**: no steering criteria, no judge, no Lambda
  - **prompt shortening**: `"optimizationConfig": {"shortenPrompt": true}`
- dataset: a subset of the model-evaluation dataset [evaluation/model/linux-qa.jsonl](../evaluation/model/linux-qa.jsonl)
  - `prompt` -> `inputVariables.question`
  - `referenceResponse` -> `referenceResponse` (used by the default judge)
  - 2 samples per category x 5 categories = **10 samples** (limit: 1 to 100)
- the baseline template is **deliberately wordy** (repeated and filler instructions), so there is something to shorten

| Item                | Value                                                |
| ------------------- | ---------------------------------------------------- |
| input               | `prompt/devops-advpo.jsonl`                          |
| templates / samples | 1 / 10                                               |
| model               | `deepseek.v3.2`                                      |
| evaluation          | default (Accuracy, Completeness, Expression Quality) |
| shortening          | enabled                                              |
| output              | `s3://$BUCKET/prompt/advpo/`                         |

---

### Input dataset

- original prompt

```txt
You are a senior DevOps engineer and an experienced interview coach, and you have many years of hands-on experience with Linux, cloud and CI/CD systems.
Your job is to answer the Linux question below as carefully, accurately and helpfully as you possibly can.

Please follow all of these requirements very carefully:
- Always keep your answer short and under 100 words in total.
- Begin your answer with one sentence that directly and clearly answers the question.
- After that sentence, please list the key points as bullet points.
- Whenever it is relevant, please mention one real-world example or one command that people use in practice.
- If you are not sure about the answer, do not guess, and simply reply with \"I don't know\".
- Do not add greetings, apologies or any unnecessary introduction or conclusion.

Question: {{question}}
Answer:
```

---

- Input dataset `devops-advpo.jsonl`
  - must be one object per line
  - the following just for pretty-printeds

```json
{
  "version": "bedrock-2026-05-14",
  "templateId": "devops-linux-qa",
  "promptTemplate": "You are a senior DevOps engineer and an experienced interview coach, and you have many years of hands-on experience with Linux, cloud and CI/CD systems.
Your job is to answer the Linux question below as carefully, accurately and helpfully as you possibly can.

Please follow all of these requirements very carefully:
- Always keep your answer short and under 100 words in total.
- Begin your answer with one sentence that directly and clearly answers the question.
- After that sentence, please list the key points as bullet points.
- Whenever it is relevant, please mention one real-world example or one command that people use in practice.
- If you are not sure about the answer, do not guess, and simply reply with \"I don't know\".
- Do not add greetings, apologies or any unnecessary introduction or conclusion.

Question: {{question}}
Answer:",
  "optimizationConfig": { "shortenPrompt": true },
  "evaluationSamples": [
    {
      "inputVariables": [
        { "question": "What is the difference between a process and a thread in Linux?" }
      ],
      "referenceResponse": "A process has its own address space, file descriptors and resources. Threads ..."
    },
    {
      "inputVariables": [
        { "question": "How do you find and kill a process that is listening on port 8080?" }
      ],
      "referenceResponse": "Find it with ss -tlnp | grep 8080, lsof -i :8080 or fuser 8080/tcp ..."
    }
  ]
}
```

---

### Upload dataset

```sh
export BUCKET=$(terraform -chdir=terraform/project output -raw project_bucket_name)

aws s3 cp prompt/prompt_advpo/lab_advpo/devops-advpo.jsonl s3://$BUCKET/prompt/advpo/input/devops-advpo.jsonl
```

---

### Create job

- the output URI must end with `/`
- `shortenPrompt` is **not** a CLI option; it is set in the input file only

```sh
aws bedrock create-advanced-prompt-optimization-job   \
--job-name devops-advpo-shorten   \
--job-description "Optimize and shorten the DevOps assistant prompt"    \
--input-config s3Uri=s3://$BUCKET/prompt/advpo/input/devops-advpo.jsonl   \
--output-config s3Uri=s3://$BUCKET/prompt/advpo/output/   \
--model-configurations '[{
      "modelId": "deepseek.v3.2",
      "inferenceConfig": {"temperature": 0.2, "topP": 0.9, "maxTokens": 512}
  }]'

# {
#     "jobArn": "arn:aws:bedrock:us-east-1:099139718958:advanced-prompt-optimization-job/14f1a2de7c16"
# }

export JOB_ARN=arn:aws:bedrock:us-east-1:099139718958:advanced-prompt-optimization-job/14f1a2de7c16
export JOB_ID=${JOB_ARN##*/}
```

- use the same inference parameters as the app prompt, so the result transfers directly

---

### Check job

```sh
# list jobs
aws bedrock list-advanced-prompt-optimization-jobs
# {
#     "jobSummaries": [
#         {
#             "jobArn": "arn:aws:bedrock:us-east-1:099139718958:advanced-prompt-optimization-job/14f1a2de7c16",
#             "jobName": "devops-advpo-shorten",
#             "jobStatus": "InProgress",
#             "creationTime": "2026-12-15T00:38:47.751000+00:00",
#             "lastModifiedTime": "2026-12-15T00:39:00.119000+00:00"
#         }
#     ]
# }

aws bedrock get-advanced-prompt-optimization-job --job-identifier $JOB_ARN   --query jobStatus --output text
# Completed

```

---

### Read results

```sh
# get result
aws s3 ls s3://$BUCKET/prompt/advpo/output/$JOB_ID/
# 2026-12-14 19:52:51      64452 advanced_prompt_optimization_results.jsonl

# download result
aws s3 cp s3://$BUCKET/prompt/advpo/output/$JOB_ID/advanced_prompt_optimization_results.jsonl ./advpo-results.jsonl
```

- check in the result:
  - **original vs optimized** prompt template
  - **score** per sample (higher is better), original vs optimized
  - **latency / TTFT** per model
  - shortening: **original and optimized token counts** and `compressionRatio`
    - `compressionRatio` = optimized / original; **lower = shorter**
    - `1.0` means the optimizer could not find a shorter prompt that scores at least as high, so the **original** is returned
- next step: copy the optimized template into the managed prompt (new variant/version, see [Lab: Using a prompt within App](prompt.md)), then re-run `chatbot.py` and the model evaluation to confirm

---

- in concolse

![advpo01](./img/advpo01.png)

![advpo02](./img/advpo02.png)

![advpo03](./img/advpo03.png)

![advpo04](./img/advpo04.png)

![advpo05](./img/advpo05.png)

---

### Optimized Prompt

- before:

```txt
You are a senior DevOps engineer and an experienced interview coach, and you have many years of hands-on experience with Linux, cloud and CI/CD systems. Your job is to answer the Linux question below as carefully, accurately and helpfully as you possibly can.
```

- After:

```txt
You are a senior DevOps engineer. Answer the Linux question below.
```

---

### Clean up

```sh
aws bedrock batch-delete-advanced-prompt-optimization-job --job-identifiers $JOB_ARN
# {
#     "errors": [],
#     "advancedPromptOptimizationJobs": [
#         {
#             "jobIdentifier": "arn:aws:bedrock:us-east-1:099139718958:advanced-prompt-optimization-job/14f1a2de7c16",
#             "jobStatus": "Deleting"
#         }
#     ]
# }

aws s3 rm s3://$BUCKET/prompt/advpo/ --recursive
```
