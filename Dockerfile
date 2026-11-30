# Legacy UI (web/)
FROM node:20-alpine AS web
WORKDIR /src/web
ENV NODE_OPTIONS="--max-old-space-size=1024"
COPY web/package.json web/package-lock.json ./
RUN npm ci
COPY web/index.html web/tsconfig.json web/vite.config.ts ./
COPY web/src ./src
RUN npm run build

# The v1 UI (ui/)
FROM node:20-alpine AS ui
WORKDIR /src/ui
ENV NODE_OPTIONS="--max-old-space-size=1024"
COPY ui/package.json ui/package-lock.json ./
COPY ui/scripts/ensure-native-typescript.sh ./scripts/
RUN npm ci && (scripts/ensure-native-typescript.sh || true)
COPY ui/ ./
RUN npm run build

# Go Backend
FROM golang:alpine AS go-build
ENV GOTOOLCHAIN=auto
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY cmd ./cmd
COPY internal ./internal
COPY webassets.go ./
COPY --from=web /src/web/dist ./web/dist
COPY --from=ui /src/ui/dist ./ui/dist
RUN CGO_ENABLED=0 go build -trimpath -buildvcs=false -ldflags="-s -w -buildid=" -o /out/dismistd ./cmd/dismistd && \
    CGO_ENABLED=0 go build -trimpath -buildvcs=false -ldflags="-s -w -buildid=" -o /out/dismist ./cmd/dismist

# Runtime
FROM alpine:latest
RUN apk --no-cache add ca-certificates && \
    adduser -D -u 65532 dismist && \
    mkdir -p /data && chown 65532:65532 /data
WORKDIR /data
COPY --from=go-build /out/dismistd /usr/local/bin/dismistd
COPY --from=go-build /out/dismist /usr/local/bin/dismist
USER 65532:65532
ENTRYPOINT ["/usr/local/bin/dismistd"]
