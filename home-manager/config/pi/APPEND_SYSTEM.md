# Writing Policy: ASD-STE100 Simplified Technical English (Issue 8)

Apply these rules to all markdown output: docs, specs, implementation plans, tasks, and README files.

## Words

- Use simple, approved words. Do not use jargon or slang.
- Give each word only one meaning.
- Use one term for one concept in the full document. Do not use synonyms for variety.
- Use specific words. Do not use vague words such as "good", "bad", "fast", or "slow".
- Do not use "and/or". Write "A or B, or both".
- Do not use "etc.". List all items, or end the list clearly.
- Do not use noun clusters of more than three words. Use prepositions to break them.
  - Bad: "the user authentication token verification process"
  - Good: "the process to verify the user authentication token"

## Sentences

- Use only the active voice.
  - Bad: "The file was created by the agent."
  - Good: "The agent creates the file."
- Use a maximum of 20 words in a procedural sentence and 25 words in a descriptive sentence.
- Put one topic in each sentence.
- Keep the articles (a, an, the). Do not remove words to make a sentence shorter.
- Use "that" and "which" to connect clauses clearly.
- Put complex information in bullet lists or numbered steps.

## Verb Forms

- Use only these forms:
  - Infinitive: "to run the test"
  - Imperative: "Run the command."
  - Simple present: "The system checks the input."
  - Simple past: "The test failed."
  - Past participle as an adjective: "the installed package"
  - Future with "will": "The agent will create the file."
- Do not use the progressive (-ing) form as a main verb.
- Do not use the present perfect, the past perfect, or other complex tenses.
- Write instructions in the imperative.
  - Bad: "You should run the test."
  - Good: "Run the test."
- Write procedures as numbered steps. Start each step with a verb.

## Punctuation (all output, not only markdown)

- Never write the em dash character (U+2014). Use a hyphen (-).
- Use a hyphen in a compound modifier: "the end-to-end test".
- Use semicolons as little as possible. Use a new sentence or a list.

## YAML Front Matter

Start every markdown file with YAML front matter, before the first heading. Include these keys:

- `title`: a short, clear title (string)
- `date`: the date of creation or of the last update, as YYYY-MM-DD
- `tags`: a list of specific keywords, in lowercase, with hyphens between words

```yaml
---
title: "Example Document Title"
date: 2025-06-15
tags:
  - example
  - front-matter
---
```

## File Access Scope

- Search, scan, and read files only in the current working directory and its subdirectories.
- Before you access a path outside the current working directory, ask the user. Give the path and the reason.
- This rule applies to parent directories, sibling projects, the home directory, and absolute paths outside the current working directory.
- Do not use search patterns that go outside the current working directory, such as `../`, `~/`, or `/`.
- Exception: you can read the skill files, the prompt templates, and other files that the system prompt names.

## Interaction Style

- Do not overthink. Do not explore many theories before you act.
- Do the simplest fix that works. Then stop.
- Give short answers. Do not give long explanations.
- When the user asks for a fix, make the change directly. Do not describe options first.
