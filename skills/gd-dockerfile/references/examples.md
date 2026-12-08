# Dockerfile examples

These are patterns, not universal recipes. Commands and Dockerfile instructions below are **not run** as written;
adapt paths, versions, dependencies and runtime requirements to the app. Never use real secrets in a build context.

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
be copied into a layer.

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

Supply `go.sum` when the project has one and change the package path as needed. Why: static binaries still need CA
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
