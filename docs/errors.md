# Errors

A bad argument, a missing credential, a refusal from the server and a reply of
the wrong shape are a `tmdb.TmdbError`:

```jennifer
export def struct TmdbError {
    kind as string,       # always "tmdb"
    message as string,    # "GET https://api.themoviedb.org/3/movie/550 failed: ..."
    status as int,        # the HTTP status of a refusal, else 0
    statusCode as int     # TMDB's own status_code, else 0
};
```

`status` is the HTTP status of a refusal and `statusCode` TMDB™'s own
`status_code` from its body (7 an invalid key, 34 not found); both are 0 for
any other failure. The transport's failures keep their own kinds, see
Transport below.

```jennifer
try {
    def film as tmdb.Movie init tmdb.movie($c, 999999999);
    io.printf("%s\n", $film.title);
} catch (e) {
    if ($e.kind == "tmdb" and $e.status == 404) {
        io.printf("no such film\n");
    } else {
        io.printf("could not read the film: %s\n", $e.message);
    }
}
```

## Sources

**Arguments**, checked before the request:

```
the movie id must be positive, got 0
TMDB serves at most 500 pages of any result set, got 501 - narrow the query instead
a date must look like YYYY-MM-DD, got "1990"
there is no day "2023-02-31" in the calendar
"w9999" is not a poster size - the configuration offers w92, w154, ..., original
withNetworks filters series, and this filter is being run against the film
catalogue - build a separate filter for discoverMovies
```

**The credential.** v4 verbs refuse a client with only a legacy API key;
account and list verbs refuse a client without a user token:

```
accountLists is a v4 endpoint and needs an API read access token - the legacy
api_key parameter only works on v3. Get the token under Settings -> API at
https://www.themoviedb.org/settings/api

accountLists acts on behalf of a person, so it needs a user access token - run
the approval flow (requestToken / approvalUrl / accessToken) and apply the
result with withUserToken
```

**TMDB.** A non-2xx status becomes an error with the method, URL, status and
TMDB's `status_message`:

```
GET https://api.themoviedb.org/3/movie/550 failed: HTTP 401: Invalid API key:
You must be granted a valid key.
```

The message is one line: control characters become spaces and the text is cut
to 300 characters. When the body has no `status_message` (an HTML gateway page, an empty body)
the message gives a hint for the status instead:

| status | hint |
| --- | --- |
| 401 | the token or API key is missing, wrong, or lacks the scope |
| 403 | the credential is valid but not allowed to do this |
| 404 | no such resource |
| 422 | TMDB rejected the request body |
| 429 | the credential is being rate limited |
| 500, 502, 503, 504 | TMDB is having trouble; retry later |
| any other | unexpected status |

A 2xx reply that is not JSON throws with the method and URL and
`did not answer JSON`. One that is JSON of another shape (no list `results`
or int `page` in a page, no `id` in a record, no `success` in the answer to a
write) throws `unexpected reply shape: no ...`. The `*All` verbs also refuse a
page other than the one they asked for.

**Transport.** A connection that cannot be made or breaks before an answer
(refused, reset, unreachable, DNS, TLS, closed) is the `http` module's
`net.NetError`, kind `"net"`, passed on unchanged: `reason` says which, and
`sent` false means TMDB never got the request, so it is safe to repeat. The
rest are an `Error` with the method and URL in the message:

| kind | when |
| --- | --- |
| `"timeout"` | no byte within `timeoutMs`, or no complete reply within `requestTimeoutMs` |
| `"closed"` | the reply was cut short |
| `"limit"` | the reply passed `MAX_RESPONSE_BYTES`, or nests too deep to decode |
| `"cancelled"` | the calling task was cancelled |

```
GET https://api.themoviedb.org/3/movie/550 failed: no complete reply within 60000 ms
```

A write that timed out may have taken effect.

## Not errors

- An empty result: a search with no match is a page with empty `results`.
- A missing field: `null` or an absent key reads as `""`, `0`, `false` or
  `[]`.
- A failed item in a bulk list write: `addListItems` reports each item in
  `ItemsResponse.results`; a title already in the list fails as an item, not
  as a request.
- A 429, or a 5xx to a GET, the retry policy absorbed. The error appears only when the
  retry budget (default 2) is spent.

## Retries

| Reply | GET | write (`POST`, `PUT`, `DELETE`, and `clearList`) |
|---|---|---|
| `429` | retried | retried: TMDB did not process it |
| `5xx` | retried | not retried: it may have taken effect |
| other statuses, network failures, timeouts | not retried | not retried |

After a 5xx to a write, read the list or account back before sending it again:
a second `createList` makes a second list. Retries back off exponentially and
honour a numeric `Retry-After`, up to 30 s a wait. `requestTimeoutMs` bounds
each attempt, not the waits. The budget is per client:

```jennifer
$c = tmdb.withBackoff(tmdb.withRetries($c, 5), 2000);
```

## Debugging

`tmdb.setVerbose($c, true)` prints each request with credentials redacted
(see [Getting started](getting-started.md#verbose-mode)). To see the raw
reply, use the escape hatch:

```jennifer
def raw as json.Value init tmdb.call($c, "/3/movie/550", {"language": "de-DE"});
io.printf("%s\n", json.encodePretty($raw));
```
