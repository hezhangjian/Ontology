# Ontology

Ontology is an open Data and AI platform.

It provides trusted business context for applications, models, and AI agents—connecting data, decisions, and operations.

## Quick start

### Serve the application

Install the dependencies, then build and serve the portal and backend with Maven and JDK 25:

```bash
pnpm install
pnpm serve
```

`pnpm serve` builds the portal, packages it into `target/ontology.jar`, and runs the Spring Boot server with the default
`local` profile on `0.0.0.0:4242`.
Open `http://localhost:4242` locally or `http://<server-ip>:4242` from another machine. The portal and `/api/v1` API share the same origin.
Management endpoints are under `/api/actuator`, including `/api/actuator/health` and `/api/actuator/info`.
Press `Ctrl+C` to stop the server.

To package manually with the bundled portal:

```bash
pnpm build
mvn -Pportal clean package
```

To run the existing build without rebuilding:

```bash
java -jar target/ontology.jar --server.address=0.0.0.0
```

The `local` profile uses in-memory H2 and initializes its tables from `src/main/resources/db/local/schema.sql`;
data is discarded when the process exits. It supports basic ontology management and loading the portal's management
pages without external infrastructure. PostgreSQL migrations, message consumers, scheduled background work, and
projection storage initialization are disabled in this profile. Keep the local schema aligned when changing the
PostgreSQL migrations. Other workflows still require further local adaptation; object search with published types,
pipeline execution, and model inference depend on their external services.

To use the full infrastructure, configure the required values in `docker/.env` following `docker/.env.example`,
including `POSTGRES_PASSWORD`, `POSTGRES_URL`, and `POSTGRES_USER`, then run `SPRING_PROFILES_ACTIVE=postgres pnpm serve`.

The backend dependencies and build plugins are declared directly in `pom.xml`; `portal` only bundles the frontend.
The Flink job keeps its Java 17 build and dependencies in `pom-flink.xml`. Build it with `mvn -f pom-flink.xml package`
or `make flink-package`.

### Simple ontology development

Use pnpm to start the portal and backend with hot reload:

```bash
pnpm install
pnpm dev:all
```

The portal is available at `http://localhost:5173`, and the backend uses the same default `local` profile at `http://localhost:4242`.
Vite proxies `/api` requests to the backend during development. Set `VITE_API_BASE_URL` only when using a separate API origin.

### Full local stack

Use Docker Compose when you need all local infrastructure components:

```bash
docker compose -f docker/docker-compose.yml up -d
```

Stop the full local stack:

```bash
docker compose -f docker/docker-compose.yml down
```

## Documentation

See `docs/README.md` for project documentation.

AI-assisted ontology construction is available at `/ontology/ai-build`. Configure `DEEPSEEK_API_KEY`,
`DEEPSEEK_BASE_URL`, and `DEEPSEEK_MODEL`, then use the document-to-model review workflow.
See [AI ontology construction](docs/ai-ontology-build.md) for setup, review steps, and current delivery boundaries.

## API Contracts

See `openapi/README.md` for REST API contracts and authoring guidance.
