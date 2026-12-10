<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="design/logo/butine-horizontal-blanc.svg">
    <img src="design/logo/butine-horizontal-anthracite.svg" width="320" alt="Butine logo: an open honeycomb cell with a honey grain, next to the word butine">
  </picture>
</p>

# Butine

A mobile app for keeping up with **scientific papers**: you describe the topics you follow in plain English, and every morning Butine shows the new **arXiv** papers that really match them. A **Flutter** app talks to a **FastAPI** backend; a **Python worker** reads arXiv, compares each paper with each topic through **local embeddings** stored in **PostgreSQL + pgvector**, and has **Claude Haiku** write a plain-English headline for every match.

> Personal project · 2026 · Solo project
> 📐 [Design decisions (ADRs)](docs/adr/) · 🎨 [Brand](docs/BRAND.md) · 📖 [Glossary](GLOSSARY.md)

<p align="center">
  <img src="docs/screens/feed.png" width="200" alt="Feed: the All pill selected, a Top picks for you title in honey, a top pick card with its headline, two key figures (4× less memory, −0.2% accuracy), the original title and a Hardware drawer tag, then two smaller cards">
  <img src="docs/screens/paper.png" width="200" alt="Paper detail: the headline, the original title, the two key figures, authors, source and date, the Hardware drawer tag, the abstract and a Read on arXiv button">
  <img src="docs/screens/drawer.png" width="200" alt="Hardware drawer: its icon and Ready status, its prompt about FPGA and ASIC accelerators, its latest papers and a Delete drawer button">
  <img src="docs/screens/new-drawer.png" width="200" alt="New drawer form: name Batteries, a grid of icons with the battery one selected, the prompt Solid-state battery electrolytes and a Create button">
</p>
<p align="center"><sub>Feed, paper, drawer and new drawer. <b>Design mockups</b> (<a href="design/mockups/">design/mockups/</a>), which the Flutter screens follow closely; the papers are made up.</sub></p>

## The idea

Keyword alerts miss the papers that use other words, and let through those that only cite the keyword. In Butine the user creates **drawers**: a topic with a short name, an icon and a **prompt** written in plain English ("anomaly detection on industrial time series", "solid-state electrolyte batteries").

- Each drawer keeps the papers close enough to its prompt (its **matches**), and a global feed gathers all of them.
- The closest matches are **top picks**: Butine reads them in full and pulls out a few **key figures** (a number with a short label), the first author's affiliation and whether the code is published.
- Every match gets a **headline**: one sentence that says what the paper finds, read in place of its title. The app always links back to arXiv.
- A new drawer is filled at once with matching papers from the last 7 days (**backfill**).

The catalog is fixed (one source per arXiv archive, the same for every user), papers are kept 30 days, and accounts are anonymous: the app gets a user id on first launch, without a password.

## How it works

```mermaid
flowchart LR
    app["Flutter app<br/>(Android)"] -->|"REST /v1<br/>X-User-Id"| api["API<br/>FastAPI"]
    api --> db[("PostgreSQL<br/>+ pgvector")]

    subgraph worker["Worker (one loop, a cycle then a 60 s pause)"]
        fetch["fetch<br/>arXiv API, every 3 h"]
        embed["embed papers and prompts<br/>granite-embedding-small (local)"]
        match["record matches<br/>cosine ≥ 0.81, top pick ≥ 0.86"]
        llm["headlines and top pick readings<br/>Claude Haiku"]
        fetch --> embed --> match --> llm
    end

    arxiv["arXiv<br/>export.arxiv.org/api<br/>arxiv.org/html"] --> fetch
    arxiv --> llm
    worker --> db
```

1. Every 3 hours, the worker reads each archive of the catalog through the **arXiv API** (one request every 3 s, as its terms ask) and stores the new papers.
2. It embeds each paper (title + abstract) and each prompt with **`ibm-granite/granite-embedding-small-english-r2`**, run on the CPU with **fastembed**; the vectors live in Postgres with **pgvector**.
3. It records the **matches** in a table: a paper whose cosine similarity with a prompt reaches 0.81 is a match, 0.86 a top pick. The feed endpoints only read that table.
4. With an Anthropic API key, it asks **Claude Haiku** for a headline for each match, and reads each top pick's HTML version on arXiv to extract its key figures. The text is kept in memory only, never stored ([ADR 0016](docs/adr/0016-texte-complet-des-top-picks-sans-stockage.md)). Without a key, the feed simply shows the titles.

The worker is a plain Python loop, not a task queue ([ADR 0004](docs/adr/0004-worker-en-simple-boucle.md)): each pass is bounded (papers embedded, headlines written, top picks read per cycle), and an LLM answer that is off format is retried at the next pass, a few times at most.

## What I did

- **Product and domain** – wrote the idea, then a [glossary](GLOSSARY.md) of the domain terms used everywhere in the code, and **16 ADRs** ([docs/adr/](docs/adr/)) for the decisions: Postgres + pgvector instead of a separate vector database, a fixed catalog, the embedding model, a global match threshold, anonymous accounts, API versioning, the arXiv API instead of RSS feeds…
- **Backend** (`backend/`) – FastAPI + SQLAlchemy + Alembic migrations, the arXiv reader, the matching in SQL, the plans (2 drawers free, 10 paid: the oldest drawers stay active, the others are frozen), the LLM steps behind one `LLM` interface so that tests use a fake, and a CLI to sync the catalog and change a user's plan.
- **Mobile app** (`mobile/`) – Flutter, MVVM with view models and repositories: onboarding, the feed with its drawer pills and top picks, a paper's detail with its key figures, creating and deleting a drawer, settings with the light/dark theme. The **Dart API client is generated** from the backend's OpenAPI schema ([ADR 0010](docs/adr/0010-client-dart-genere.md)).
- **Design** – the brand (name, logo, colours, fonts) in [docs/BRAND.md](docs/BRAND.md), the logo generated by scripts in [design/logo/](design/logo/), and an HTML mockup of every screen in [design/mockups/](design/mockups/) before coding it.
- **Tests and CI** – about 150 pytest tests against a real Postgres, about 190 Flutter unit and widget tests, and a GitHub Actions workflow that also checks that the committed OpenAPI schema and the generated client match the backend.

## Not implemented yet

- **Categories, Saved and Search**: the three tabs of the bottom bar are shown but disabled, and the Save and Share buttons of a paper do nothing yet.
- **Accounts**: users are anonymous, one per device (an id stored on the phone). There is no sign-in yet, so drawers cannot move to another device.
- **Payment**: the paid plan exists in the backend, but it is set by hand with `python -m app.cli set-plan`; in-app purchases through the stores are only decided ([ADR 0007](docs/adr/0007-paiement-par-les-stores.md)).
- **Stores**: the app runs on Android from source and is not published yet.

## REST API

Every route is under `/v1`. The routes of a user need the `X-User-Id` header returned by `POST /v1/users`.

| Route | Description |
|---|---|
| `POST /users` | create an anonymous user, returns its id |
| `POST /drawers` | create a drawer (name, icon, prompt); `403` when the plan's limit is reached |
| `GET /drawers` | the user's drawers, with their status (pending, ready, frozen) |
| `DELETE /drawers/{id}` | delete a drawer |
| `GET /feed` | the global feed: matches of all the user's active drawers, recent top picks first |
| `GET /drawers/{id}/feed` | the feed of one drawer |
| `GET /papers` | the latest papers of the catalog, optionally of one `source` |
| `GET /sources` | the active sources of the catalog |
| `GET /stats` | the last worker cycle, number of sources and papers |
| `GET /health` | health check |

The interactive documentation is served by FastAPI at `http://localhost:8000/docs`.

## Run it locally

Requires Docker with Compose and, for the app, Flutter and an Android emulator.

```bash
git clone https://github.com/spyadrian/butine.git && cd butine

echo "ANTHROPIC_API_KEY=sk-ant-..." > .env     # optional: without it, no headlines nor key figures
docker compose up -d --build                  # Postgres, API on 127.0.0.1:8000, worker
docker compose exec api python -m app.cli sync-sources   # load the catalog from backend/sources.yaml
```

The worker then reads arXiv on its own. Run the app on the emulator (it reaches the host's API at `10.0.2.2:8000`):

```bash
cd mobile
flutter pub get
flutter run                                   # or: --dart-define=API_BASE_URL=http://<host>:8000
```

Tests, as in CI:

```bash
docker compose up -d db
cd backend && uv sync && uv run ruff check . && uv run pytest
cd ../mobile && flutter analyze && flutter test
```

## Repository structure

```
├── backend/              API and worker (Python 3.14, uv)
│   ├── app/api/v1/       REST routes
│   ├── app/services/     arXiv reader, matching, plans, headlines, top picks, worker cycle
│   ├── migrations/       Alembic migrations
│   ├── tests/            pytest, against Postgres
│   └── sources.yaml      the catalog
├── mobile/               Flutter app
│   ├── lib/ui/           screens and their view models
│   ├── lib/data/         repositories and the generated API client
│   └── test/             unit and widget tests
├── design/               logo, palette and HTML mockups of every screen
├── docs/                 idea, brand and ADRs (in French)
├── GLOSSARY.md           domain terms (in French)
└── docker-compose.yml    Postgres + pgvector, API, worker
```

## Tech

Python · FastAPI · SQLAlchemy · Alembic · PostgreSQL · pgvector · embeddings (fastembed, IBM Granite) · Claude API (Haiku) · arXiv API · Flutter · Dart · MVVM · OpenAPI client generation · Docker Compose · pytest · GitHub Actions · ADRs

## Credits

- Paper metadata and texts come from [arXiv](https://arxiv.org/); thank you to arXiv for use of its open access interoperability.
- Embedding model [granite-embedding-small-english-r2](https://huggingface.co/ibm-granite/granite-embedding-small-english-r2) by IBM (Apache 2.0).
- Fonts [Inter](https://rsms.me/inter/) and [Literata](https://github.com/googlefonts/literata) under the SIL Open Font License (`mobile/assets/fonts/`).
