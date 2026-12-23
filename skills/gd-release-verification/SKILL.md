---
name: gd-release-verification
description: Use before you report a feature done, after a deploy, when a web release must be verified live, or when a pull request changes what a user sees and needs a proof artifact.
license: MIT
metadata:
  author: gusdecool
  version: "1.0"
---

# Release verification and proof

A task is done only when the owner can use the feature end to end. A merged pull request or a passing test with a fake
client is not verification.

## Done means usable

- Plan the user path from the start (a download is reachable, a login really sends its email, a page is deployed).
- Test that path end to end before you report done.

## After a deploy

1. Verify with the real production config, not a test double. Copy the environment (mail mode, region, sender) of a
   reference app that already works in production.
2. Read the live logs yourself and check for the success line and for no error.
3. List what you cannot verify (for example the owner's inbox) as an owner step.

## Web release check

- Read the app's health endpoint after the deploy. It returns the running commit as
  `{"status":"ok","version":"<sha>"}` (keep existing fields), set at image build from the release commit.
- If health has no `version`, add it in the same ticket as its own pull request and release, then verify with it. Do
  not sweep other repos; fix each repo the first time a release touches it.
- For a change visible only after sign-in, open the page in the Orca browser (`orca-cli` skill), where the owner is
  usually already signed in.
- Report "could not verify" only after both fail, and name what is missing.
- Check the `www` redirect only for a site that already has one (see `gd-infra-conventions`); a missing `www` host
  is not a fault.

## Proof artifact for UI pull requests

A pull request that changes what a user sees (a page, component, style or UI flow) carries a proof artifact:

- Before and after screenshots, the checks that ran and the pages checked.
- Publish with `gh pr-artifact publish <PR> proof.md --attach '<image>#<alt text>'`, one `--attach` per image, each
  referenced in the Markdown by file name.
- Republish after new commits; the same name updates the artifact.
- If the extension is unavailable (it is a GitHub preview feature), put the screenshots in the PR description.
- A backend-only pull request needs no proof artifact.
- When the page came from an approved mockup, add the side-by-side comparison from `gd-design-template` rule 5.
