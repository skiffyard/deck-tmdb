# More recipes

## Resolve IMDb ids to TMDB records

```jennifer
#!/usr/bin/env -S jennifer run
use io;
import "@skiffyard/tmdb/" as tmdb;

def c as tmdb.Client init tmdb.clientFromEnv();

for (def id in ["tt0076759", "tt0903747", "nm0000158"]) {
    def hits as tmdb.FindResults init tmdb.findByImdb($c, $id);
    if (len($hits.movies) > 0) {
        io.printf("%-12s film   %s (%s)\n",
            $id, $hits.movies[0].title, tmdb.year($hits.movies[0].releaseDate));
    } elseif (len($hits.shows) > 0) {
        io.printf("%-12s series %s (%s)\n",
            $id, $hits.shows[0].title, tmdb.year($hits.shows[0].releaseDate));
    } elseif (len($hits.people) > 0) {
        io.printf("%-12s person %s\n", $id, $hits.people[0].title);
    } else {
        io.printf("%-12s no match\n", $id);
    }
}
```

## Sign a person in and build them a list

```jennifer
#!/usr/bin/env -S jennifer run
use io;
import "@skiffyard/tmdb/" as tmdb;

def c as tmdb.Client init tmdb.clientFromEnv();

# 1. ask for a token, 2. have it approved, 3. trade it in
def pending as tmdb.RequestToken init tmdb.requestToken($c);
io.printf("approve this, then press return:\n  %s\n", tmdb.approvalUrl($pending.requestToken));
io.readLine();

def granted as tmdb.AccessToken init tmdb.accessToken($c, $pending.requestToken);
$c = tmdb.withUserToken($c, $granted.accessToken);
io.printf("signed in as account %s\n", $granted.accountId);

# fill a fresh list from a discovery query
def made as tmdb.StatusResponse init tmdb.createList($c, "Best of the nineties", "", false);

def f as tmdb.DiscoverFilter init tmdb.sortedBy(
    tmdb.withMinVotes(
        tmdb.releasedBetween(tmdb.discoverFilter(), "1990-01-01", "1999-12-31"), 2000),
    tmdb.SORT_RATING_DESC);

def items as list of tmdb.ListItem init [];
for (def m in tmdb.discoverMovies($c, $f, 1).results) {
    $items[] = tmdb.listItem(tmdb.MediaKind.Movie, $m.id);
}

def added as tmdb.ItemsResponse init tmdb.addListItems($c, $made.id, $items);
io.printf("added %d of %d\n", countSucceeded($added), len($items));

def l as tmdb.ListDetails init tmdb.listDetails($c, $made.id, 1);
io.printf("%s: %d titles\n", $l.name, $l.itemCount);

func countSucceeded(answer as tmdb.ItemsResponse) {
    def n as int init 0;
    for (def outcome in $answer.results) {
        if ($outcome.success) {
            $n = $n + 1;
        }
    }
    return $n;
}
```

## Mirror what changed today

```jennifer
#!/usr/bin/env -S jennifer run
use io;
import "@skiffyard/tmdb/" as tmdb;

def c as tmdb.Client init tmdb.withBackoff(tmdb.withRetries(tmdb.clientFromEnv(), 5), 2000);

def page as int init 1;
def seen as int init 0;
def batch as tmdb.ChangePage init tmdb.changedMovies($c, "", "", $page);

io.printf("%d films changed\n", $batch.totalResults);

while (true) {
    for (def entry in $batch.results) {
        if ($entry.adult) {
            continue;
        }
        try {
            def film as tmdb.Movie init tmdb.movie($c, $entry.id);
            io.printf("%7d  %s\n", $film.id, $film.title);
            $seen = $seen + 1;
        } catch (e) {
            # a change entry can name a record that has since been deleted
            io.printf("%7d  skipped: %s\n", $entry.id, $e.message);
        }
    }
    if ($page >= 3 or not tmdb.morePages($batch.page, $batch.totalPages)) {
        break;
    }
    $page = $page + 1;
    $batch = tmdb.changedMovies($c, "", "", $page);
}

io.printf("refreshed %d\n", $seen);
```
