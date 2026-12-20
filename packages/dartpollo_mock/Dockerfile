# A small image with only the compiled command. Build it in this folder:
#   docker build -t dartpollo_mock .
# For both common kinds of computers:
#   docker buildx build --platform linux/amd64,linux/arm64 -t dartpollo_mock .

FROM dart:3.13 AS build
WORKDIR /app
COPY pubspec.yaml ./
COPY bin ./bin
COPY lib ./lib
# The package is part of a workspace, which is not in this folder.
RUN sed -i '/^resolution: workspace$/d' pubspec.yaml \
  && dart pub get \
  && mkdir -p /data \
  && dart compile exe bin/dartpollo_mock.dart -o /app/dartpollo_mock

FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /app/dartpollo_mock /dartpollo_mock
COPY --from=build --chown=65532:65532 /data /data
USER 65532:65532
WORKDIR /mock
# Others can reach a container, so the server asks for a password. Set it with
# DARTPOLLO_MOCK_TOKEN or DARTPOLLO_MOCK_TOKEN_FILE. There is no default.
ENV DARTPOLLO_MOCK_HOST=0.0.0.0 DARTPOLLO_MOCK_PORT=4000
EXPOSE 4000
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s \
  CMD ["/dartpollo_mock", "health"]
ENTRYPOINT ["/dartpollo_mock"]
