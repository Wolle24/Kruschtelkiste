FROM --platform=$BUILDPLATFORM node:22-alpine AS web
WORKDIR /src/web
COPY web/package.json web/package-lock.json ./
RUN npm ci
COPY web/ ./
RUN npm run build

FROM --platform=$BUILDPLATFORM golang:1.27-alpine AS server
WORKDIR /src/server
COPY server/go.mod server/go.sum ./
RUN go mod download
COPY server/ ./
COPY --from=web /src/server/web ./web
ARG TARGETOS TARGETARCH
RUN CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH go build -trimpath -ldflags="-s -w" -o /out/kruschtelkiste . && mkdir /out/data

FROM gcr.io/distroless/static-debian12:nonroot
COPY --from=server /out/kruschtelkiste /kruschtelkiste
COPY --from=server --chown=nonroot:nonroot /out/data /data
ENV KRUSCHTEL_DATA=/data
VOLUME /data
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s CMD ["/kruschtelkiste", "health"]
ENTRYPOINT ["/kruschtelkiste"]
