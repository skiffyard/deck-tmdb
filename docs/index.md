# @skiffyard/tmdb

A typed Jennifer client for [The Movie Database™](https://www.themoviedb.org).

This deck is part of [Skiffyard](https://github.com/skiffyard), small community decks for [Jennifer](https://jennifer-lang.dev/).

```jennifer
use io;
import "@skiffyard/tmdb/" as tmdb;

def c as tmdb.Client init tmdb.clientFromEnv();
def hits as tmdb.MoviePage init tmdb.searchMovies($c, "blade runner", 1);

for (def m in $hits.results) {
    io.printf("%s (%s)  %.1f\n", $m.title, tmdb.year($m.releaseDate), $m.voteAverage);
}
```

## Coverage

| topic | endpoints |
| --- | --- |
| [Search](searching.md) | movie, tv, person, multi, collection, company, keyword |
| [Discovery](discovery.md) | `/discover/movie`, `/discover/tv`, behind a filter builder |
| [Movies](movies.md) | details, credits, images, videos, keywords, recommendations, similar, reviews, release dates, external ids, translations, alternative titles, watch providers, now playing, popular, top rated, upcoming, latest |
| [Series](shows.md) | details, credits, aggregate credits, images, videos, keywords, content ratings, episode groups, recommendations, similar, reviews, external ids, translations, alternative titles, watch providers, airing today, on the air, popular, top rated, latest |
| [Seasons and episodes](shows.md) | details, credits, aggregate credits, images, videos, external ids |
| [People](people.md) | details, movie / tv / combined credits, images, external ids, popular, latest |
| [Catalogue](catalog.md) | collections, companies, networks, keywords, reviews, credits, `find` |
| [Browsing](browsing.md) | trending, genres, certifications, watch providers, change feeds |
| [Configuration](images.md) | images, countries, languages, primary translations, jobs, time zones |
| [v4 auth](authentication.md) | request token, approval URL, access token, logout |
| [v4 account](account.md) | lists, favourites, ratings, watchlists, recommendations |
| [v4 lists](lists.md) | create, read, update, delete, clear, add and remove items, item status |

[v3 and v4](api.md) explains the two API generations and what the deck adds
on top, [Errors](errors.md) lists what can fail and the messages, [Recipes](recipes.md)
has complete programs, and the [cheatsheet](cheatsheet.md) lists every export.

## Attribution

This product uses the TMDB API but is **not endorsed or certified by TMDB**.
Using the API means agreeing to its
[terms of use](https://www.themoviedb.org/api-terms-of-use), which require you
to attribute TMDB in any application built on it. The watch-provider data is
JustWatch™'s and carries its own attribution requirement.

## Trademarks

JustWatch™ is a trademark of JustWatch GmbH. YouTube™ is a trademark of
Google LLC. Vimeo™ is a trademark of Vimeo.com, Inc. IMDb™ is a trademark of
IMDb.com, Inc. TMDB™, The Movie Database™ and other product and company
names may be trademarks of their respective owners. They are used only to
identify the products this deck works with. This deck is an independent
project, not affiliated with, sponsored or endorsed by TMDB, JustWatch GmbH
or any other service named here.
