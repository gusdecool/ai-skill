# Dockerfile examples

These are patterns, not universal recipes. Adapt paths, versions, dependencies and runtime requirements to the app.
Never use real secrets in a build context.

## .dockerignore

```dockerignore
.git
**/.git
.env
.env.*
**/.env
**/.env.*
*.log
**/*.log
node_modules
**/node_modules
vendor
**/vendor
coverage
**/coverage
test-results
**/test-results
dist
**/dist
build
**/build
.vscode
**/.vscode
.idea
**/.idea
.DS_Store
**/.DS_Store
```

Only add an exception for an example env file if the build actually needs it. Why: excluded files cannot accidentally
be copied into a layer. Before excluding `vendor`, `dist` or `build`, check whether they hold vendored Go
dependencies, prebuilt artifacts or application source. Why: excluding required build inputs breaks the build.

## Go on scratch

```dockerfile
FROM golang:1.25-bookworm AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -o /out/app ./cmd/app

FROM scratch
COPY --from=build /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/
COPY --from=build /out/app /app
USER 65532:65532
ENTRYPOINT ["/app"]
```

This example expects `go.sum`; omit it from `COPY` when the project has none, and change the package path as needed.
Why: static binaries still need CA
certificates for HTTPS; scratch has neither accounts nor a shell.

## Node

```dockerfile
FROM node:24-bookworm-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
RUN npm run build && npm prune --omit=dev && mkdir -p node_modules

FROM node:24-bookworm-slim
WORKDIR /app
COPY --from=build /app/package.json ./
COPY --from=build /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
USER 65532:65532
CMD ["node", "dist/server.js"]
```

Adapt build output and production dependencies; keep files owned by root and writable data elsewhere. Why: the Node
runtime needs its production packages, but not its build tools or writable application code.

## Node with pnpm

Set a pinned `packageManager` in `package.json` and commit `pnpm-lock.yaml`. Why: the build installs exactly that pnpm
version, and the frozen lockfile makes installs repeatable. Do not use Corepack: Node 25 and later do not ship it.

```dockerfile
# syntax=docker/dockerfile:1
FROM node:26-trixie-slim AS build
WORKDIR /app
COPY package.json pnpm-lock.yaml ./
RUN pm="$(node -p 'require("./package.json").packageManager.split("+")[0]')" && npm install -g "$pm"
RUN --mount=type=cache,id=pnpm-store,target=/pnpm/store pnpm install --frozen-lockfile --store-dir=/pnpm/store
COPY . .
RUN --mount=type=cache,id=pnpm-store,target=/pnpm/store \
    pnpm run build && CI=true npm_config_store_dir=/pnpm/store pnpm prune --prod && mkdir -p node_modules

FROM node:26-trixie-slim
WORKDIR /app
COPY --from=build /app/package.json ./
COPY --from=build /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
USER 65532:65532
CMD ["node", "dist/server.js"]
```

The cache mount saves package downloads across builds. Why: source changes need not fetch unchanged packages again.

## Python

```dockerfile
FROM python:3.13-slim-bookworm AS build
WORKDIR /build
COPY requirements.txt ./
RUN python -m venv /opt/venv && /opt/venv/bin/pip install --no-cache-dir -r requirements.txt

FROM python:3.13-slim-bookworm
WORKDIR /app
COPY --from=build /opt/venv /opt/venv
COPY app.py ./
USER 65532:65532
CMD ["/opt/venv/bin/python", "app.py"]
```

Pin project dependencies and adapt the application files. If native packages need compilers, install them only in the
build stage and retain required shared libraries in the runtime. Why: Python packages can depend on native libraries.

## Build secrets

```dockerfile
# syntax=docker/dockerfile:1
FROM alpine:3.21
RUN --mount=type=secret,id=build_token,required=true test -s /run/secrets/build_token
```

```sh
docker build --secret id=build_token,src=/path/outside/context/secret-file -t example-app:after .
```

The actual build command must consume the mounted file without copying or printing its contents. Why: secret mounts
are temporary, but a command can still leak a secret into its output or a layer.
