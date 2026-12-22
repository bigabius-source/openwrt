#!/bin/sh
# Build one deduplicated Hiddify input from every saved subscription profile.
set -eu
APP="${APP:-/tmp/sulfat-router}"
PERSIST_DIR="${SULFAT_PERSIST_DIR:-/etc/sulfat/subscriptions}"
command -v jq >/dev/null 2>&1 || { echo "jq is required to build the shared server pool" >&2; exit 1; }
mkdir -p "$APP"
STAGE="$APP/.server-pool.$$"
mkdir -p "$STAGE"
cleanup(){ rm -rf "$STAGE"; }
trap cleanup EXIT HUP INT TERM
: > "$STAGE/candidates.jsonl"
: > "$STAGE/outbounds.jsonl"
: > "$STAGE/endpoints.jsonl"
: > "$STAGE/metadata.jsonl"
: > "$STAGE/seen.txt"
escape_name(){
 printf '%s' "$1" | sed 's/[[:cntrl:]]/ /g'
}
for dir in "$PERSIST_DIR"/catalog/*; do
 [ -d "$dir" ] && [ -s "$dir/parsed.json" ] && [ -s "$dir/source.txt" ] || continue
 id="${dir##*/}"
 url="$(cat "$dir/source.txt")"
 name="$(printf '%s' "$url" | sed -n 's#^[a-zA-Z]*://\([^/:?#]*\).*#\1#p')"
 [ -n "$name" ] || name="Подписка $id"
 name="$(escape_name "$name")"
 if ! jq -e 'type=="object" and ((.outbounds|type)=="array" or (.endpoints|type)=="array")' "$dir/parsed.json" >/dev/null 2>&1; then
  echo "Skipping invalid parsed profile: $id; bytes=$(wc -c < "$dir/parsed.json" 2>/dev/null || echo 0); outbounds_type=$(jq -r '.outbounds|type' "$dir/parsed.json" 2>/dev/null || echo invalid)" >&2
  continue
 fi
 jq -c --arg id "$id" --arg name "$name" '
  .outbounds[]? |
  select(type=="object" and ((.type // "") as $type | (["direct","block","dns","selector","urltest","balancer","loadbalance"] | index($type)) == null)) |
  {kind:"outbound",source_id:$id,source_name:$name,original_tag:(.tag // "server"),object:.}
 ' "$dir/parsed.json" >> "$STAGE/candidates.jsonl"
 jq -c --arg id "$id" --arg name "$name" '
  .endpoints[]? |
  select(type=="object") |
  {kind:"endpoint",source_id:$id,source_name:$name,original_tag:(.tag // "endpoint"),object:.}
 ' "$dir/parsed.json" >> "$STAGE/candidates.jsonl"
done
while IFS= read -r row; do
 [ -n "$row" ] || continue
 kind="$(printf '%s' "$row" | jq -r '.kind')"
 object="$(printf '%s' "$row" | jq -c '.object')"
 canonical="$(printf '%s' "$object" | jq -cS 'del(.tag)')"
 hash="$(printf '%s' "$kind:$canonical" | sha256sum | awk '{print substr($1,1,20)}')"
 pool_tag="sf_$hash"
 if ! grep -Fqx "$pool_tag" "$STAGE/seen.txt"; then
  printf '%s\n' "$pool_tag" >> "$STAGE/seen.txt"
  printf '%s\n' "$object" | jq -c --arg tag "$pool_tag" '.tag=$tag' >> "$STAGE/$([ "$kind" = endpoint ] && echo endpoints || echo outbounds).jsonl"
 fi
 printf '%s\n' "$row" | jq -c --arg tag "$pool_tag" '. + {pool_tag:$tag}' >> "$STAGE/metadata.jsonl"
done < "$STAGE/candidates.jsonl"
outbound_count="$(wc -l < "$STAGE/outbounds.jsonl" | tr -d ' ')"
endpoint_count="$(wc -l < "$STAGE/endpoints.jsonl" | tr -d ' ')"
total=$((outbound_count+endpoint_count))
[ "$total" -gt 0 ] || {
 printf '{"outbounds":[],"endpoints":[]}\n' > "$STAGE/server-pool.json"
 printf '{"items":[],"count":0}\n' > "$STAGE/server-pool-index.json"
 mkdir -p "$APP"
 mv "$STAGE/server-pool.json" "$APP/server-pool.json"
 mv "$STAGE/server-pool-index.json" "$APP/server-pool-index.json"
 echo "No saved proxy outbounds found." >&2
 exit 0
}
jq -n --slurpfile out "$STAGE/outbounds.jsonl" --slurpfile end "$STAGE/endpoints.jsonl" '{outbounds:$out,endpoints:$end}' > "$STAGE/server-pool.json"
jq -s '
 group_by(.pool_tag) |
 map({
  tag:.[0].pool_tag,
  tagDisplay:.[0].original_tag,
  type:.[0].object.type,
  server:.[0].object.server,
  server_port:.[0].object.server_port,
  sources:(map(.source_name)|unique),
  source_ids:(map(.source_id)|unique)
 }) |
 {items:[{tag:"Общий пул",selected:"lowest",items:.}],count:(length)}
' "$STAGE/metadata.jsonl" > "$STAGE/server-pool-index.json"
jq -e '(.outbounds|type=="array") and (.endpoints|type=="array")' "$STAGE/server-pool.json" >/dev/null
mv "$STAGE/server-pool.json" "$APP/server-pool.json"
mv "$STAGE/server-pool-index.json" "$APP/server-pool-index.json"
chmod 0600 "$APP/server-pool.json" "$APP/server-pool-index.json"
echo "Shared server pool built: $outbound_count outbounds, $endpoint_count endpoints."
