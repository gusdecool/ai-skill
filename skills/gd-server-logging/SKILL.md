---
name: gd-server-logging
description: Use when you write or change server code that handles requests, errors, startup config or external calls, or when you document where an app's logs live.
license: MIT
metadata:
  author: gusdecool
  version: "1.0"
---

# Server error logging

Every server error must be readable from the logs, so an agent can find the cause and fix it without guessing.

## What to log

- Log a 5xx response, a panic and a failed external call with these structured fields: the error text, its type, a
  request id and the route.
- Return the same request id in the `X-Request-Id` response header.
- Never log an error as null or empty: if the error value has no text, log its type and where it was caught.
- At startup, log which optional config is set, as booleans only (for example `ses_configured=true`).

## What never to log

- Secrets, tokens and request bodies.
- A token that appears inside an error text: redact it before logging.

## Document it in the repo

State in the repo docs where the logs live (for example the log group or the container log command) and the exact
command or query to read them, including how to filter by request id.

## Check

- A test or a manual request that forces a 500 shows one log line with all four fields and the matching header.
