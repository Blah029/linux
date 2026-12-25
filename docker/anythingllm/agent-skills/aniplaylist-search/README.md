# Aniplaylist search

Custom AnythingLLM agent skill. Folder name `aniplaylist-search` must
match `hubId` in `plugin.json`.

## Purpose

Search AniPlaylist (`https://aniplaylist.com/`) for anime openings,
endings, and OST tracks by anime name, song title, or artist, and
return official Spotify, Apple Music, Deezer, and YouTube Music links.

## How it works

- Primary: AniPlaylist's public, search-only Algolia index
  (`songs_prod`). The `Referer: https://aniplaylist.com/` header is
  required — Algolia returns `403` without it.
- Fallback: `GET https://aniplaylist.com/.well-known/search?q=...`
  (Markdown), used only if the Algolia call fails. It is rate-limited
  (observed `429`); the handler surfaces `Retry-After` instead of
  retrying.

## Configuration

`setup_args` defaults are the public Algolia credentials shipped in
AniPlaylist's own JS. They are not secrets. Override them in
Settings → Agent Skills → Custom Skills only if AniPlaylist rotates
the app ID, API key, or index name. Do not put them in `.env`.

## Usage

Invoke via `@agent`, e.g.:

- "Find the Naruto opening 1 on AniPlaylist"
- "Search AniPlaylist for One Piece Opening 11"
- "Find openings by artist FLOW on AniPlaylist"

Parameters: `query` (string, required in practice), `limit` (number,
1–10, default 5). The handler always returns a string.

## Deployment note

Adding the `agent-skills` volume requires
`docker compose up -d --force-recreate` — `docker compose restart` is
insufficient. Skills imported later via the AnythingLLM UI will be
written into this repo's `agent-skills/` directory.
