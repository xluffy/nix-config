---
title: "Coding Agents"
date: 2026-11-06
tags:
  - coding-agents
  - pi-agent
  - claudecode
---

# Coding Agents

All coding agents in this repo share a common writing policy: all markdown output must follow ASD-STE100 Simplified Technical English. This policy is enforced via `APPEND_SYSTEM.md` (pi-agent) and `CLAUDE.md` (claudecode).

The same files also contain a diagram rule. Write each diagram as Mermaid code in an HTML comment. Put an image link after the comment.
Run `mermaid-drawio <document>.md` to render the PNG files with the draw.io web theme. The package is in `pkgs/mermaid-drawio/`. Its `CHANGELOG.md` records the history.

You might be wondering why I have so many coding agents in this repo. I have `claudecode`, `pi-agent`,
and a few others (`codex`, `cursor`, `antigravity-cli`). The last three are mostly for testing and are used very rarely.

## Why so many?

**Claude Code** from Anthropic is a top-tier, market-leading coding agent, so there's no reason not to try it. My
company uses Anthropic models through Google Vertex AI. Personally, though, I don't like it because I think it's
a bit bloated. I also don't want to customize it, so I don't find its output particularly outstanding.

However, Anthropic currently has some of the best models in the world - Opus 4.8 and, more recently, Fable - both
of which are widely regarded as state-of-the-art for coding. Since we're not currently constrained by token usage
or budget, Claude Code paired with Opus still delivers excellent overall results.

## Pi

For personal projects, I use Chinese models such as DeepSeek or Xiaomi's MiMo Pro because they're much fucking cheaper
than Anthropic. I'm completely satisfied with the output - the quality is excellent. With Pi, I customize the
model selection based on the folder path, especially when I'm working on company projects.

When using DeepSeek, I need a coding agent that supports it. DeepSeek doesn't have an official coding agent
(although recently there's Reasonix - a DeepSeek-native coding agent, though still not official). I chose Pi almost
randomly after spending about two minutes reading a comparison between Pi and OpenCode. I ended up choosing Pi
simply because I had a positive impression of it.

I've customized Pi to use Anthropic models through Google Vertex AI. Previously, it worked extremely well, and I
frequently used Pi + Opus 4.8 for company projects. Recently, however, the response speed and token throughput
have become strangely slow. I think Anthropic did something wrong - similar to issue
[#6278](https://github.com/earendil-works/pi/issues/6278) - because Claude Code still performs normally.

My initial experience with Pi was extremely good. The documentation is easy to understand - I only needed about
30 minutes to read through everything and understand how Pi works. Pi is also very lightweight (unlike Claude,
which I find rather bloated), and I really like Pi's prompt templates.

I actually know [Armin Ronacher](https://github.com/mitsuhiko), who is the second-largest contributor to the
project alongside [Mario Zechner](https://github.com/badlogic). I knew Armin from his work on Sentry and because
he's the creator of the Flask framework. I've also read many of his blog posts over the years, so I already had
a very positive impression of him.

I really love Pi. One feature I especially like is that whenever I want to customize something (themes, packages,
extensions, prompt templates, or skills), Pi automatically scans its own source code to find the relevant
implementation. I think that's incredibly cool.

Another thing - which I believe is Pi's biggest selling point, and something I haven't seen in other coding
agents - is how it reinterprets my prompts back to me. Even if my prompt is short, packed with keywords, or full
of typos, Pi rewrites it into a clear, structured form and shows it to me. That way I can read it and confirm
that the agent, the model, and I all share the same understanding. If Pi got it wrong, I just correct it in the
next prompt until we're aligned. I don't know what this soft skill is called, but it's excellent.

I honestly have nothing to complain about, and Pi remains my primary coding agent.

## antigravity-cli

I have a Google AI Pro subscription, so I installed `antigravity-cli` here as well. I mainly use Gemini because
it can be shared with my family and includes 5 TB of Google Drive storage. However, my wife says that Gemini Pro
isn't as good as the free version of ChatGPT.

Sometimes I use `antigravity-cli` for code review with Gemini Pro - that's about the only case where I reach for it.

That's my current lineup. Pi for daily work and the rest for specific needs. Different
tools for different jobs.
