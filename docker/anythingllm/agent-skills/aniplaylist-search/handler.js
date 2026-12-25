// handler.js — Aniplaylist search via the site's public Algolia index.
// No external dependencies: Node 18+ global fetch only.
module.exports.runtime = {
  handler: async function ({ query, limit }) {
    const note = (msg) => {
      if (typeof this.introspect === "function") this.introspect(msg);
    };
    try {
      const callerId = `${this.config.name}-v${this.config.version}`;
      if (!query || !String(query).trim()) {
        return "No search query was provided. Please provide an anime name, song title, or artist to search AniPlaylist.";
      }
      const hitsPerPage = Number.isFinite(Number(limit))
        ? Math.min(10, Math.max(1, Math.floor(Number(limit))))
        : 5;
      const appId =
        this.runtimeArgs?.ANIPLAYLIST_ALGOLIA_APP_ID || "P4B7HT5P18";
      const apiKey =
        this.runtimeArgs?.ANIPLAYLIST_ALGOLIA_API_KEY ||
        "cd90c9c918df8b42327310ade1f599bd";
      const index =
        this.runtimeArgs?.ANIPLAYLIST_ALGOLIA_INDEX || "songs_prod";
      note(`${callerId} searching AniPlaylist for "${query}"...`);

      const timeout = typeof AbortSignal !== "undefined" && AbortSignal.timeout
        ? AbortSignal.timeout(15000)
        : undefined;
      const response = await fetch(
        `https://${appId}-dsn.algolia.net/1/indexes/${index}/query`,
        {
          method: "POST",
          headers: {
            "X-Algolia-Application-Id": appId,
            "X-Algolia-API-Key": apiKey,
            // Required: Algolia returns 403 "Method not allowed with this referer" without it.
            Referer: "https://aniplaylist.com/",
            "User-Agent": "AnythingLLM-AniPlaylist-Skill/1.0",
            "Content-Type": "application/json",
          },
          body: JSON.stringify({ query: String(query).trim(), hitsPerPage, page: 0 }),
          signal: timeout,
        }
      );
      if (!response.ok) throw new Error(`Algolia request failed with HTTP ${response.status}`);
      const data = await response.json();
      const hits = Array.isArray(data.hits) ? data.hits : [];
      if (hits.length === 0) {
        return `No AniPlaylist results found for "${query}". Try a different anime name, song title, or artist.`;
      }
      const results = hits.map((hit) => {
        const links = {};
        for (const link of hit.links || []) {
          if (link.platform && link.link && !(link.platform in links)) {
            links[link.platform] = link.link;
          }
        }
        return {
          anime: (hit.anime_titles || [])[0] || null,
          title: (hit.titles || [])[0] || null,
          type: hit.song_type || null,
          number: hit.song_number || null,
          song_key: hit.song_key || null,
          artists: hit.display_artists || [],
          platforms: hit.platforms || [],
          aniplaylist_url: hit.short_link || null,
          preview_url: hit.preview_url || null,
          thumbnail: hit.thumbnail || null,
          links,
        };
      });
      return JSON.stringify({ query, count: results.length, results });
    } catch (e) {
      // Fallback: the agent search endpoint AniPlaylist injects into its pages.
      try {
        const fallbackTimeout =
          typeof AbortSignal !== "undefined" && AbortSignal.timeout
            ? AbortSignal.timeout(15000)
            : undefined;
        const fallback = await fetch(
          `https://aniplaylist.com/.well-known/search?q=${encodeURIComponent(String(query || ""))}`,
          {
            headers: { "User-Agent": "AnythingLLM-AniPlaylist-Skill/1.0" },
            signal: fallbackTimeout,
          }
        );
        if (fallback.ok) {
          const text = (await fallback.text()).slice(0, 4000);
          return `AniPlaylist Algolia search failed (${e.message}); fallback .well-known/search result:\n${text}`;
        }
        if (fallback.status === 429) {
          const retryAfter = fallback.headers.get("retry-after") || "unknown";
          return `Aniplaylist search failed (${e.message}). Fallback was rate-limited (HTTP 429, retry after ${retryAfter}s). Please retry later.`;
        }
        return `Aniplaylist search failed: ${e.message} (fallback HTTP ${fallback.status})`;
      } catch (fallbackError) {
        return `Aniplaylist search failed: ${e.message} (fallback also failed: ${fallbackError.message})`;
      }
    }
  },
};
