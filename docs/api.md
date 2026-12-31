# v3 and v4

TMDB™ serves two API generations from one host, `https://api.themoviedb.org`.
**v4** (`/4/...`) has bearer authentication, the user approval flow, accounts
and custom lists, but cannot search or describe a film. **v3** (`/3/...`) has
the catalogue: films, series, seasons, episodes, people, credits, images,
videos, genres, discovery and watch providers.

The v4 *API Read Access Token* is a bearer credential both generations accept,
so one `Client` with one token reaches `/3/movie/550` and `/4/list/8175284`
alike.

What the deck does on top of the HTTP API:

- Replies are value-semantic structs. A `null` or missing field reads as `""`,
  `0`, `false` or `[]`, so a struct is always safe to read. A reply that is
  not of the endpoint's kind (a page without `results`, a record without its
  `id`) is an error.
- Films and series share field names: `title` is filled from `title` or
  `name`, `releaseDate` from `release_date` or `first_air_date`, and the
  discovery filter writes `primary_release_date.gte` or `first_air_date.gte`
  as the catalogue needs.
- Arguments are checked before the request: a zero id, a page outside
  1..500, an image size that does not exist for that kind, a path carrying
  `..`.
- A failure is a `tmdb.TmdbError` (kind `"tmdb"`), carrying TMDB's own
  `status_message` when there is one, and the HTTP `status` and TMDB's
  `statusCode` as fields; a network failure is a `net.NetError` (kind
  `"net"`), and an exchange that timed out, was cut short, passed a cap or was
  cancelled is kind `"timeout"`, `"closed"`, `"limit"` or `"cancelled"`.
- `tmdb.call`, `tmdb.callPost`, `tmdb.callPut` and `tmdb.callDelete` reach
  any endpoint without a typed verb.
