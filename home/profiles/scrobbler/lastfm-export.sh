# Export a Last.fm user's scrobble history into SQLite; re-runs only fetch new scrobbles.
# Usage: lastfm-export [user]   (user from the argument, $LASTFM_USER, or a prompt)
# Credentials come from $LASTFM_API_KEY / $LASTFM_API_SECRET, falling back to multi-scrobbler's lastfm.json.

lastfm_user="${1:-${LASTFM_USER:-}}"
if [[ -z "$lastfm_user" ]]; then
  if [[ ! -t 0 ]]; then
    echo "Set LASTFM_USER or pass the user as an argument" >&2
    exit 1
  fi
  read -rp "Last.fm user: " lastfm_user
fi
# Guards the database path below; Last.fm usernames are limited to these characters anyway.
if [[ ! "$lastfm_user" =~ ^[A-Za-z0-9_-]+$ ]]; then
  echo "Invalid Last.fm user: '$lastfm_user'" >&2
  exit 1
fi
# One database per user: resuming from MAX(uts) is only correct within a single history.
db="${LASTFM_DB:-${XDG_DATA_HOME:-$HOME/.local/share}/lastfm/$lastfm_user.db}"
api="https://ws.audioscrobbler.com/2.0/"

ms_config="${XDG_CONFIG_HOME:-$HOME/.config}/multi-scrobbler/lastfm.json"
api_key="${LASTFM_API_KEY:-$(jq -r '.[0].data.apiKey // empty' "$ms_config" 2>/dev/null || true)}"
api_secret="${LASTFM_API_SECRET:-$(jq -r '.[0].data.secret // empty' "$ms_config" 2>/dev/null || true)}"
if [[ -z "$api_key" ]]; then
  echo "Set LASTFM_API_KEY (or configure $ms_config)" >&2
  exit 1
fi

mkdir -p "$(dirname "$db")"
sqlite3 "$db" <<'SQL'
CREATE TABLE IF NOT EXISTS scrobbles (
  uts INTEGER NOT NULL,
  artist TEXT NOT NULL,
  track TEXT NOT NULL,
  album TEXT,
  artist_mbid TEXT,
  track_mbid TEXT,
  album_mbid TEXT,
  url TEXT,
  raw TEXT NOT NULL,
  PRIMARY KEY (uts, artist, track)
);
CREATE VIEW IF NOT EXISTS plays AS
  SELECT datetime(uts, 'unixepoch') AS played_at, artist, track, album FROM scrobbles;
SQL

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

fetch() {
  local page="$1" attempt key sig=""
  local -A params=(
    [method]=user.getrecenttracks [user]="$lastfm_user" [api_key]="$api_key"
    [limit]=200 [from]="$from" [to]="$to" [page]="$page"
  )
  if [[ -n "$api_secret" ]]; then
    # api_sig = md5 of the params sorted by name, concatenated as name+value, then the secret.
    sig="$(for key in $(printf '%s\n' "${!params[@]}" | sort); do printf '%s%s' "$key" "${params[$key]}"; done
      printf '%s' "$api_secret")"
    params[api_sig]="$(printf '%s' "$sig" | md5sum | cut -d' ' -f1)"
  fi
  local args=(--data-urlencode format=json)
  for key in "${!params[@]}"; do args+=(--data-urlencode "$key=${params[$key]}"); done

  for attempt in 1 2 3 4 5; do
    if curl -sS --retry 3 -G "$api" "${args[@]}" >"$tmp" && ! jq -e '.error' "$tmp" >/dev/null; then
      return 0
    fi
    # 8 = backend error, 11/16 = temporarily unavailable, 29 = rate limited
    if jq -e '.error | IN(8, 11, 16, 29) | not' "$tmp" >/dev/null 2>&1; then
      jq -r '"Last.fm error \(.error): \(.message)"' "$tmp" >&2
      exit 1
    fi
    sleep $((attempt * 5))
  done
  echo "Giving up on page $page" >&2
  exit 1
}

from="$(sqlite3 "$db" 'SELECT COALESCE(MAX(uts), 0) FROM scrobbles')"
# Pinning `to` keeps page boundaries stable while new scrobbles arrive mid-export.
to="$(date +%s)"

fetch 1
pages="$(jq -r '.recenttracks."@attr".totalPages | tonumber' "$tmp")"
total="$(jq -r '.recenttracks."@attr".total' "$tmp")"
echo "Fetching $total scrobbles for $lastfm_user in $pages pages into $db"

# Oldest page first, so an interrupted run resumes from MAX(uts) without leaving a gap.
for ((page = pages; page >= 1; page--)); do
  fetch "$page"
  jq '.recenttracks.track
      | if type == "array" then . else [.] end
      | map(select(."@attr".nowplaying != "true"))' "$tmp" >"$tmp.page"
  sqlite3 "$db" "
    INSERT OR IGNORE INTO scrobbles
    SELECT
      CAST(json_extract(value, '$.date.uts') AS INTEGER),
      json_extract(value, '$.artist.\"#text\"'),
      json_extract(value, '$.name'),
      NULLIF(json_extract(value, '$.album.\"#text\"'), ''),
      NULLIF(json_extract(value, '$.artist.mbid'), ''),
      NULLIF(json_extract(value, '$.mbid'), ''),
      NULLIF(json_extract(value, '$.album.mbid'), ''),
      json_extract(value, '$.url'),
      value
    FROM json_each(readfile('$tmp.page'))"
  rm -f "$tmp.page"
  printf '\rpage %d/%d' "$((pages - page + 1))" "$pages"
  # Last.fm allows ~5 requests per second per key.
  sleep 0.25
done
echo

sqlite3 -list -noheader "$db" "SELECT COUNT(*) || ' scrobbles stored, newest ' || datetime(MAX(uts), 'unixepoch') FROM scrobbles"
