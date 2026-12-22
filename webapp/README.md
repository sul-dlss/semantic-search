# Semantic Search Webapp

Search, matching excerpts, AI summaries, chat and the MCP endpoint come from the
[Searchlight](https://github.com/projectblacklight/searchlight) engine. This application holds
Stanford's configuration (`config/initializers/searchlight.rb`, `CatalogController`), login,
branding, documentation page and chat evaluations.

To work on both at once, point Bundler at a local checkout:

```sh
bundle config set --local local.blacklight-searchlight /path/to/searchlight
```

## Embedding configuration

Embedding requests are sent to a [LiteLLM proxy](https://docs.litellm.ai/blog/gemini_embedding_2_ga)
using its OpenAI-compatible `POST /v1/embeddings` endpoint. Configure:

- `LITELLM_API_BASE`: proxy API base URL, with or without `/v1` (production uses
  `https://dlss-aigateway-prod.stanford.edu/v1/`)
- `LITELLM_API_KEY`: proxy master or virtual key
- `LITELLM_EMBEDDING_MODEL`: optional proxy model alias; defaults to `gemini-embedding-2`

The configured LiteLLM proxy must expose that alias for `gemini/gemini-embedding-2`.
The application requests 768-dimensional embeddings to match the Solr vector field.

## Solr hybrid search

Hybrid catalog searches use Solr 10.1's combined query handler to fuse a lexical
ranking (metadata and chunk text) with a vector ranking using RRF. Configure the
collection's `solrconfig.xml` with a `/hybrid` request handler of class
`solr.CombinedQuerySearchHandler` and a search component of class
`solr.CombinedQueryComponent` named `combined_query`. The webapp sends hybrid
requests to `/hybrid`; keyword and vector requests continue to use `/select`.

## Chat configuration

The `/chat` page uses the same LiteLLM proxy through its OpenAI-compatible streaming
`POST /v1/chat/completions` endpoint. In addition to `LITELLM_API_BASE` and
`LITELLM_API_KEY`, configure:

- `LITELLM_CHAT_MODEL`: the LiteLLM model alias used for chat completions. The model
  must support OpenAI-compatible tool calling and streaming.

The system prompt and conversation, tool, and output limits are server-controlled Rails settings
under `config.searchlight.chat`; Searchlight sets the defaults and
`config/initializers/searchlight.rb` can override them. The assistant can invoke only this
application's read-only MCP tool definitions. Conversations are held in the browser
and are not persisted by Rails.

Each MCP tool invocation writes two structured log events. `start_mcp_tool.searchlight` records
the tool name and input immediately before execution; `mcp_tool.searchlight` records its
outcome, duration, and bounded result metadata afterward. Both include the Rails
request ID for correlation.

Search results also load an AI summary asynchronously using the same LiteLLM configuration.
Because that summary only rewrites metadata it was handed, it asks for a smaller output budget,
set by `config.searchlight.chat.summary_max_output_tokens`.

Requests do not send `reasoning_effort`, so the model uses its default thinking level. The
gateway rejects `reasoning_effort` for `gemini-4-hydrogen` with a 400: LiteLLM translates it to a
thinking budget, and the model accepts only a thinking level.

Every `llm_request.searchlight` log event records `first_content_token_ms` alongside `duration_ms`.
The gap between them is time the model spent before producing prose — connecting, queueing, or
generating reasoning tokens.
The summary uses metadata from up to 20 results on the displayed page, respecting the
current search and filters. It does not retrieve full document text. Long summaries
initially show five lines and can be expanded or dismissed.

## Chat quality evaluations

The black-box evaluation task asks the deployed `/chat` endpoint a set of questions,
then uses an independent LiteLLM model to judge each answer against a semantic reference
answer and rubric. It also verifies that cases marked `require_citations` include a
Markdown link whose HTTP(S) URL matches a verified source returned by the application. Cases live in
`lib/chat_evaluation/chat_evaluations.yml`; ordinary test runs do not make network requests.

Configure the standard `LITELLM_API_BASE` and `LITELLM_API_KEY` variables, then run:

```sh
LITELLM_EVAL_MODEL=claude-sonnet-5 \
  bin/rails chat:evaluate
```

The target defaults to `https://semantic-search-demo.stanford.edu`. Useful overrides are:

- `CHAT_EVAL_TARGET_URL`: deployment to test
- `CHAT_EVAL_CASE`: run only one case ID
- `CHAT_EVAL_RUNS`: attempts per case (default `1`)
- `CHAT_EVAL_PASS_RATE`: required fraction of passing attempts (default `1.0`)
- `CHAT_EVAL_MIN_SCORE`: minimum judge score (default `0.8`)
- `CHAT_EVAL_REPORT`: output JSON path; otherwise reports go under `tmp/chat_evaluations`

For a less noisy periodic regression check, three attempts with two required passes can
be run as:

```sh
CHAT_EVAL_RUNS=3 CHAT_EVAL_PASS_RATE=0.66 \
LITELLM_EVAL_MODEL=claude-sonnet-5 \
  bin/rails chat:evaluate
```

To exercise the Mount Damavand retrieval regression repeatedly in both fresh and retry
contexts, run:

```sh
CHAT_EVAL_CASE=kathleen_namphy_mount_damavand CHAT_EVAL_RUNS=5 \
LITELLM_EVAL_MODEL=claude-sonnet-5 bin/rails chat:evaluate

CHAT_EVAL_CASE=kathleen_namphy_recovery_from_prior_negative CHAT_EVAL_RUNS=5 \
LITELLM_EVAL_MODEL=claude-sonnet-5 bin/rails chat:evaluate
```

If you want to analyze the chatbot's responses, you can do:

Full records for the failed cases:
```
  jq '.cases[] | select(.passed | not)' tmp/chat_evaluations/20261001T143254Z.json
```

A shorter version that keeps only the failed attempts and the judge's verdict (score, reason and per-criterion results), without the long answer and source fields:
```
jq '.cases[] | select(.passed | not) | {id, question, attempts: [.attempts[] | select(.passed | not) | {attempt, citations_passed, judge}]}' tmp/chat_evaluations/20261001T143254Z.json
```

One line per failure, showing the id, score and only the criteria that failed:
```
jq -r '.cases[] | select(.passed | not) | .id as $id | .attempts[] | select(.passed | not)
  | "\($id) (score \(.judge.score)): " + ([.judge.criteria[] | select(.pass | not) | .criterion] | join("; "))' \
  tmp/chat_evaluations/20261001T143254Z.json
```

## Deployment

See [k8s/README.md](../k8s/README.md).
