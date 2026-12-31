# Design

## Scope

`@skiffyard/tmdb` is a typed client for The Movie Database™ API: the v3
catalogue (search, discovery, films, series, seasons, episodes, people,
collections, companies, networks, keywords, reviews, images, videos, watch
providers, trending, change feeds, lookups by external id) and v4 user
authentication, account collections and custom lists, all through one
`Client`. Replies are folded into structs.

Not in scope:

- **Downloading images.** The deck builds image and video URLs
  (`/configuration` sizes checked per image kind); fetching the bytes is the
  caller's choice.
- **Caching and rate-limit bookkeeping.** TMDB™'s limits are answered by
  retrying 429 with backoff; a cache belongs to the application.
- **Endpoints without a typed verb.** `call`, `callPost`, `callPut` and
  `callDelete` reach them and return decoded JSON.

## Decisions

- **A deck, not core.** TMDB is one vendor's API; the deck builds on the
  bundled `rest`, `http` and `uri` modules.
- **One `Client` value, copied by builders.** Credentials, language, region,
  adult flag, timeouts, retries, backoff and verbose mode live in `Client`;
  every `with*` builder returns a changed copy. `client`, `clientFromApiKey`
  and `clientFromEnv` (`TMDB_ACCESS_TOKEN`, `TMDB_API_KEY`, `TMDB_USER_TOKEN`,
  `TMDB_LANGUAGE`, `TMDB_REGION`, `TMDB_VERBOSE`) construct one.
- **Credentials.** A user token, when set, is preferred over the read access
  token because it carries both scopes; either goes in an `Authorization:
  Bearer` header. The legacy `api_key` query parameter is used only when no
  bearer token exists, and works on `/3` only. v4 verbs refuse locally when
  the bearer token or user token they need is missing, rather than drawing a
  401.
- **Topics layout.** `src/tmdb.j` includes one topic per API area
  (`core`, `model`, `images`, `search`, `discover`, `movies`, `shows`,
  `people`, `catalog`, `browse`, `auth`, `account`, `userlists`), each with an
  overlay beside it.
- **Discover filters in deck terms.** `DiscoverFilter` stores the deck's key
  names and translates them per catalogue at request time (release date for
  films, first air date for series; `title` or `name` sorts). A criterion the
  catalogue lacks, such as a network on a film, throws instead of being
  silently ignored by TMDB. Only the `SORT_*` constants are translated; another
  sort string is sent verbatim.
- **Requests go through `http.sendBytes`, not the `rest` verbs.** v4 removals
  put a JSON body on `DELETE`, which `rest.delete` cannot send, and a refusal
  whose body is not UTF-8 keeps its status.
- **Writes are not repeated after a 5xx.** The write may have taken effect,
  and a second `createList` makes a second list. A 429 is retried for every
  method, since TMDB did not process it. `clearList` is a write that TMDB
  defines as a `GET`, and follows the rule of the writes. `http`'s own retries
  make no such difference, so `exchangeRetrying` repeats requests itself.
- **Two time limits.** `timeoutMs` bounds each read, so a server that sends a
  byte now and then holds a call for as long as it likes. `requestTimeoutMs`
  bounds one attempt from the connect to the last byte: the request runs in a
  task that is cancelled past the deadline, which closes its socket. It covers
  an attempt rather than the call, so a long `Retry-After` does not use it up.
- **Pages capped at the API's own limit.** TMDB serves at most `MAX_PAGE`
  (500) pages and answers page 501 with a 400; the deck refuses it locally
  and stops paging at 500 whatever `total_pages` says. The `*All` helpers take
  a page budget, count the pages themselves and refuse a reply that carries
  another page number than the one asked for.
- **Bundles through `append_to_response`.** `movieBundle`, `showBundle` and
  `personBundle` fetch a record with its sub-resources in one request; their
  paged members are page 1. A reply without one of the parts is an error.
  Series append `aggregate_credits`, because
  `credits` holds only the regular cast.
- **Lenient JSON reading, strict arguments.** TMDB writes absent values as
  `null` and mixes number and string ids, so readers default to "", 0 or
  false and stringify numeric ids. The envelope is checked once per kind of
  reply: a page has a list `results` and an int `page`, a record its `id`, a
  list reply its list, the answer to a write its `success` flag. Without that
  a proxy's JSON would read as "no results". Arguments are checked before any
  request: ids must be positive (season and episode numbers may be 0, the
  specials), dates a day of the calendar as `YYYY-MM-DD`, image sizes from the
  configuration's list for that kind.
- **Media kinds.** `MediaKind` names the wire values (`tv` for a series,
  `tv_season`, `tv_episode`). Lists hold a kind plus an id because the film
  and series id spaces overlap.

## Errors

- Every error of kind `"tmdb"` is a `TmdbError`: `status` is the HTTP status
  of a refusal, `statusCode` TMDB's own `status_code` from the body (7 an
  invalid key, 34 not found); both are 0 for a bad argument, a missing
  credential or a reply of another shape.
- A refusal's message names the method, URL, `HTTP <status>` and TMDB's
  `status_message`, control characters replaced and cut to 300 characters,
  since the text ends up in terminals and logs; with no message in the body it
  gives a hint for the status instead.
- The generic kinds pass on, the request in front of the message: `"limit"`
  (the reply over the size cap, or JSON nested past `json.decode`'s limit),
  `"timeout"`, `"closed"` and `"cancelled"`. A caller that skips a title on
  `"tmdb"` must not run on after its task was cancelled.
- A transport failure (refused, reset, unreachable, DNS, TLS, a close
  before any reply) is the `http` module's `net.NetError`, kind `"net"`,
  passed on unchanged so its `reason`, `sent` and `replied` stay readable.
- Any other failure of the exchange, such as a malformed HTTP reply, is
  rewrapped as a `TmdbError` with status 0.

## Security and limits

- HTTPS only, to `API_BASE` (`https://api.themoviedb.org`); there is no
  plain-http option.
- Caller-supplied paths for the `call*` verbs are checked: a leading slash is
  required, and `//`, `..`, `?`, `#`, whitespace, a backslash and an encoded
  dot, slash or backslash are refused, so a path cannot send the bearer token
  to another host or reach another endpoint once decoded.
- String ids (review, credit, external and account ids) travel percent-encoded
  as one path segment, so no character of an id changes the path; `.` and `..`,
  which encoding leaves alone, are refused. An all-digit account id is refused
  too (v4 wants the hex account object id).
- Image and video URLs are built from data others control. The image host must
  be a plain `https://` URL, in the configuration reply as in one built by
  hand; an image path is one file name; a video key must be a video id of its
  site, since TMDB's users edit the keys.
- Transport policy per request: idle timeout `DEFAULT_TIMEOUT_MS` (15 s),
  deadline of an attempt `DEFAULT_REQUEST_TIMEOUT_MS` (60 s),
  `DEFAULT_RETRIES` (2) retries of 429, and of 5xx to a GET, with
  `DEFAULT_BACKOFF_MS` (500 ms) backoff, at most 3 redirects, replies capped at
  `MAX_RESPONSE_BYTES` (16 MiB).
- Verbose mode prints each request line with `api_key`, `access_token`,
  `request_token` and `session_id` redacted; the bearer token travels in a
  header and is never printed.

## Testing and validation

- Overlays without network access beyond loopback (270 tests) cover builders,
  argument checks, headers, query strings, the verbose transcript, error
  interpretation, the discover translation table, URL building and every JSON
  fold, fed with reply bodies taken from TMDB's documentation and kept inline
  in the overlays.
- The verbs themselves are thin and are not exercised against a server, fake
  or live; the GET and write helpers under them are, on loopback, with refusals,
  timeouts and a cancelled task.
- Every example needs a live credential, so CI only parses and lints them.
  `examples/lists.j` writes to the account (creates, edits and deletes a
  list); `examples/auth.j` runs the approval flow interactively.

## Known limitations and open questions

- No loopback fake covers the request path end to end; transport behaviour
  is tested through its helpers.
- Genre ids differ between films and series, and image size lists differ per
  image kind; the deck checks sizes but leaves genre ids to the caller.

## Dependencies on the interpreter

- Floor `jennifer >=0.29.0`, for the declared return types of the exported
  functions. It needs the default binary for the verbs (`jennifer-tiny` stubs
  `net`).
- The bundled `rest`, `http` (options, retries, size cap) and `uri` modules.
- Thrown structs classified by kind (`jennifer` `6abf345`, the error-struct
  work of M28.51 to M28.57), and transport failures as `net.NetError`
  (M28.65).
