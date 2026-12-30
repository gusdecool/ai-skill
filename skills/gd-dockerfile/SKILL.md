---
name: gd-dockerfile
description: >-
  Use when creating, editing, reviewing, fixing or optimising a Dockerfile, Containerfile or .dockerignore,
  containerising an app, or fixing an image that is large, slow to build, runs as root or stops slowly.
license: MIT
metadata:
  author: gusdecool
  version: "1.1"
---

# Dockerfile design and review

Choose create, verify or fix from the request. Verify only inspects and reports; do not edit files. Create and fix
build and run the result; fix also measures the original. Treat repo rules and deliberate choices as accepted
exceptions, with their reasons in the report. Why: reviews must respect the requested scope and app constraints.

Layers only add data: deleting a file later hides it but does not remove it from earlier layers. Changing a layer
also rebuilds all later layers. Why: both facts determine image size, secret exposure and cache reuse.

## Rules

- **D1 Context:** Check `.dockerignore` against the whole context, including nested `.env`, `.env.*`, VCS data,
  logs, test results, editor files, dependencies and build output. Exclude them; allow an example env file only if
  the build needs it. Why: any context file can reach an image layer.
- **D2 Cache:** Check Dockerfile order; copy manifests and lockfiles, install dependencies, then copy source. Put
  slow, rarely changed steps first. Why: source edits otherwise invalidate expensive dependency layers.
- **D3 Packages:** Check package installs and runtime needs; combine `apt-get update`, install and removal of package
  lists in one `RUN`. Remove editors, process viewers and database clients used only for debugging. Why: a cached
  update goes stale, and unnecessary packages increase size and exposure.
- **D4 Base:** Check runtime requirements and select the smallest suitable scratch, distroless, alpine or slim base.
  Preserve certificates, time zones, shell-dependent health checks and other actual needs. Why: a smaller base saves
  space only if the app still works. Use Debian (`slim` or full) for builder stages by default, also when the final
  stage is scratch. Why: builder size never ships, a static binary does not depend on the builder's libc, and Debian
  is easier to maintain than alpine.
- **D5 Stages:** Check the final image for compilers, source and development dependencies; build in a full image and
  copy only needed artifacts into a runtime stage. Node and Python still need their runtime and production packages.
  For static Go on scratch, set `CGO_ENABLED=0` and include CA certificates. Why: build tools need not ship to users.
- **D6 Secrets:** Check context, Dockerfile, history and final files for secrets. Use BuildKit secret mounts instead
  of `COPY`, `ARG` or `ENV`; rotate a secret already shipped in an image. Report only where a secret is (file, layer,
  variable name), never its value, and never open or print a file that may hold one. Why: image layers and history can
  expose it, even after a later deletion, and a printed value also ends up in the chat and its logs.
- **D7 User:** Check the final image configuration and file ownership; run as a numeric non-root ID such as 65532,
  including on scratch, and keep executable files unwritable by that user. Why: a compromised app should not have root
  privileges or rewrite its own code.
- **D8 Shutdown:** Check `CMD` and `ENTRYPOINT` use JSON exec form, and test that the app handles SIGTERM and drains
  in-flight requests. Why: shell form can leave a shell as PID 1, preventing the app receiving SIGTERM and causing a
  stop timeout and forced kill, typically after about 10 seconds.
- **D9 Updates:** Check every base uses a specific version tag, not `latest`; rebuild regularly and scan with Trivy or
  Docker Scout. This skill uses version tags without digest pins. The video also suggests digest pins kept current by
  Dependabot or Renovate. Why: tags move and old images can accumulate known vulnerabilities.

## Additional guidance (not from the video)

- Check which files are largest before changing bases. For Go, strip with `-ldflags="-s -w"` and build bundled tools
  with only the drivers used (for example goose's `no_*` tags). Why: big binaries can outweigh the whole base image.
- Moving to scratch also removes the shell, `/tmp`, time zones and any `HEALTHCHECK` tool. Why: check the deploy
  files and the code for each before dropping them (Go can embed zones with `-tags=timetzdata`).
- Consider BuildKit package-manager cache mounts when supported. Why: downloads can be reused across builds.
- Add a `HEALTHCHECK` only where the platform uses it and its dependencies exist in the image. Why: platforms differ
  and a missing shell or probe can make a healthy container fail.
- If native Node or Python packages fail on alpine's musl libc, use a compatible slim base. Why: prebuilt packages may
  require glibc.

See [examples](references/examples.md) for patterns. Adapt them to the application; do not copy secrets into images.

## Verify the result

Replace placeholders and adapt the health request, paths, port and timing to the app. Never print secret values;
use disposable test data. Use a local stand-in for external services and never production credentials. Why: builds
alone do not prove runtime behavior.

1. For fix, build the original first, then build the result. Record image sizes and elapsed rebuild time after a
   reversible one-line source change in each version; inspect BuildKit output for a cached dependency step. For
   create, report no baseline. Restore the source afterward. Why: these measurements show size and cache effects.
   ```sh
   docker build --progress=plain -t example-app:before .
   docker image inspect example-app:before --format '{{.Size}}'
   time docker build --progress=plain -t example-app:before .
   ```
2. Run the image and exercise the real health endpoint or main command. If it needs a database, use a local stand-in;
   report missing services or credentials as unverified, not success. Why: the app must actually work.
   ```sh
   docker run -d --name example-app-test -p 127.0.0.1:18080:8080 example-app:after
   curl --fail http://127.0.0.1:18080/health
   ```
3. Inspect the configured user, verify the process is non-root, and time shutdown with in-flight requests where
   applicable. Why: configuration alone cannot prove graceful shutdown.
   ```sh
   docker inspect example-app-test --format '{{.Config.User}}'
   docker top example-app-test
   time docker stop example-app-test
   ```
4. Inspect history and export the stopped container and image into a temporary folder outside the build context.
   Check them for secrets and build tools only with commands that print a location: file names, variable names and
   counts, as below. Do not read the saved history or a suspicious file. Give the user the location, and let them look
   at the value and rotate it.
   The marker below is a disposable canary, not a substitute for a full audit; no output means no canary match.
   Pick a temporary location outside the context if `/tmp` is inside it. Remove the folder and container.
   Why: a deleted secret may remain in an earlier layer, and a value that is read enters the chat and its logs.
   ```sh
   audit_dir="$(mktemp -d /tmp/docker-audit.XXXXXX)"
   marker='disposable-canary'
   docker history --no-trunc example-app:after > "$audit_dir/history.txt"
   docker export example-app-test > "$audit_dir/filesystem.tar"
   docker image save example-app:after -o "$audit_dir/image.tar"
   mkdir "$audit_dir/layers"
   tar -xf "$audit_dir/image.tar" -C "$audit_dir/layers"
   python3 -c 'import json,sys; print("\n".join(json.load(open(sys.argv[1]))[0]["Layers"]))' \
     "$audit_dir/layers/manifest.json" | while IFS= read -r layer; do
     if tar -xOf "$audit_dir/layers/$layer" 2>/dev/null | grep -aFq -- "$marker"; then
       printf '%s\n' 'Canary found in image layer'
     fi
   done
   if tar -xOf "$audit_dir/filesystem.tar" 2>/dev/null | grep -aFq -- "$marker"; then
     printf '%s\n' 'Canary found in final filesystem'
   fi
   # Locations only: variable names in the history, then file names and match counts per layer.
   grep -noiE '[a-z0-9_]*(token|secret|password|api_?key)[a-z0-9_]*=' "$audit_dir/history.txt"
   names='(^|/)(\.env(\..+)?|\.npmrc|\.netrc|\.git-credentials|id_(rsa|ed25519)|credentials|[^/]+\.(pem|key|p12))$'
   values='BEGIN [A-Z ]*PRIVATE KEY|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{36}'
   python3 -c 'import json,sys; print("\n".join(json.load(open(sys.argv[1]))[0]["Layers"]))' \
     "$audit_dir/layers/manifest.json" | while IFS= read -r layer; do
     tar -tf "$audit_dir/layers/$layer" | grep -E "$names" | sed "s|^|$layer: |"
     count="$(tar -xOf "$audit_dir/layers/$layer" 2>/dev/null | grep -acE "$values")"
     [ "$count" = 0 ] || printf '%s: %s lines look like a secret\n' "$layer" "$count"
   done
   docker rm example-app-test
   rm -rf "$audit_dir"
   ```

5. Scan if a scanner is already available; otherwise report the scan skipped. Do not install tools. Why: a rebuild
   cannot by itself establish vulnerability status. Prefer Trivy. Docker Scout can send details of the image to
   Docker, so ask the user before running it on a private image. Why: package lists of private code are not yours
   to share.
   ```sh
   # Not run in validation: Trivy was not installed.
   trivy image example-app:after
   docker scout cves example-app:after
   ```

Report D1–D9 findings, accepted exceptions and reasons, image size and rebuild time before and after, runtime and
shutdown results, scan status, and what could not be verified. Why: the reader needs evidence and remaining limits.

## Credit

Inspired by [Docker Image BEST Practices - From 1.1GB to 8MB](https://www.youtube.com/watch?v=4EeDdXNdP-A).
Thanks to Velum Theory for the video.
