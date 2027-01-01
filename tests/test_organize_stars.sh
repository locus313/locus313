#!/usr/bin/env bash
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
REAL_JQ=$(command -v jq) || { echo "ERROR: jq is required to run this test" >&2; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

cat > "$tmp/bin/gh" <<'MOCK_GH'
#!/usr/bin/env bash
set -euo pipefail
printf 'call\n' >> "$MOCK_GH_CALLS"
args="$*"
list_id=""
cursor=""
for arg in "$@"; do
  case "$arg" in
    listId=*) list_id="${arg#*=}" ;;
    after=*) cursor="${arg#*=}" ;;
  esac
done
if [[ "$MOCK_GH_MODE" == "api-failure" ]]; then
  echo "mock GitHub API failure" >&2
  exit 42
fi
if [[ "$MOCK_GH_MODE" == "list-items-failure" && "$args" == *'node(id: $listId)'* ]]; then
  echo "mock list-items API failure" >&2
  exit 42
fi
if [[ "$MOCK_GH_MODE" == "star-failure" && "$args" == *starredRepositories* ]]; then
  echo "mock starred-repositories API failure" >&2
  exit 42
fi
if [[ "$MOCK_GH_MODE" == "graphql-failure" && "$args" == *lists\(* ]]; then
  echo '{"errors":[{"message":"mock GraphQL error"}],"data":{"viewer":{"lists":{"nodes":[],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":0}}}}'
  exit 0
fi
if [[ "$MOCK_GH_MODE" == "empty-list-id" && "$args" == *lists\(* ]]; then
  echo '{"data":{"viewer":{"lists":{"nodes":[{"id":"","name":"DevOps / Infrastructure"}],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":1}}}}'
  exit 0
fi
if [[ "$MOCK_GH_MODE" == "empty-star-id" && "$args" == *starredRepositories* ]]; then
  echo '{"data":{"viewer":{"starredRepositories":{"nodes":[{"id":"","nameWithOwner":"example/tool","description":"tool","primaryLanguage":{"name":"HCL"},"repositoryTopics":{"nodes":[]}}],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}'
  exit 0
fi
if [[ "$args" == *updateUserListsForItem* ]]; then
  printf '%s\n' "$@" >> "$MOCK_GH_MUTATION_ARGS"
  if [[ "$MOCK_GH_MODE" == "mutation-failure" ]]; then
    echo "mock mutation failure" >&2
    exit 42
  fi
  printf '{"data":{"updateUserListsForItem":{"lists":[]}}}\n'
elif [[ "$args" == *'node(id: $listId)'* ]]; then
  if [[ "$MOCK_GH_MODE" == "paginated" || "$MOCK_GH_MODE" == "custom-only" ]]; then
    case "$list_id:$cursor" in
      LIST-OLD-MANAGED:*)
        printf '{"data":{"node":{"items":{"nodes":[{"id":"REPO-1"}],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":1}}}}\n'
        ;;
      LIST-CUSTOM:null)
        printf '{"data":{"node":{"items":{"nodes":['
        for index in $(seq 1 100); do
          if [[ "$index" -gt 1 ]]; then printf ','; fi
          printf '{"id":"OTHER-%s"}' "$index"
        done
        printf '],"pageInfo":{"hasNextPage":true,"endCursor":"ITEM-CURSOR-1"},"totalCount":101}}}}\n'
        ;;
      LIST-CUSTOM:ITEM-CURSOR-1)
        printf '{"data":{"node":{"items":{"nodes":[{"id":"REPO-1"}],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":101}}}}\n'
        ;;
      LIST-DEVOPS:*)
        printf '{"data":{"node":{"items":{"nodes":[],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":0}}}}\n'
        ;;
      LIST-AUX-*:*)
        printf '{"data":{"node":{"items":{"nodes":[],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":0}}}}\n'
        ;;
      *)
        echo "Unexpected list item query: $list_id after $cursor" >&2
        exit 2
        ;;
    esac
  elif [[ "$MOCK_GH_MODE" == "empty-item-id" ]]; then
    if [[ "$list_id" == "LIST-CUSTOM" ]]; then
      printf '{"data":{"node":{"items":{"nodes":[{"id":""}],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":1}}}}\n'
    else
      printf '{"data":{"node":{"items":{"nodes":[],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":0}}}}\n'
    fi
  elif [[ "$MOCK_GH_MODE" == "duplicate-items" ]]; then
    case "$list_id:$cursor" in
      LIST-CUSTOM:null)
        printf '{"data":{"node":{"items":{"nodes":[{"id":"REPO-1"}],"pageInfo":{"hasNextPage":true,"endCursor":"ITEM-DUP"},"totalCount":2}}}}\n'
        ;;
      LIST-CUSTOM:ITEM-DUP)
        printf '{"data":{"node":{"items":{"nodes":[{"id":"REPO-1"}],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":2}}}}\n'
        ;;
      *)
        printf '{"data":{"node":{"items":{"nodes":[],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":0}}}}\n'
        ;;
    esac
  elif [[ "$MOCK_GH_MODE" == "item-repeat" ]]; then
    if [[ "$cursor" == "ITEM-LOOP" ]]; then
      printf '{"data":{"node":{"items":{"nodes":[{"id":"OTHER-1"}],"pageInfo":{"hasNextPage":true,"endCursor":"ITEM-LOOP"},"totalCount":3}}}}\n'
    else
      printf '{"data":{"node":{"items":{"nodes":[{"id":"REPO-1"}],"pageInfo":{"hasNextPage":true,"endCursor":"ITEM-LOOP"},"totalCount":3}}}}\n'
    fi
  elif [[ "$MOCK_GH_MODE" == "already-managed" && "$list_id" == "LIST-DEVOPS" ]]; then
    printf '{"data":{"node":{"items":{"nodes":[{"id":"REPO-1"}],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":1}}}}\n'
  else
    printf '{"data":{"node":{"items":{"nodes":[],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":0}}}}\n'
  fi
elif [[ "$args" == *starredRepositories* ]]; then
  case "$MOCK_GH_MODE" in
    star-second-page|star-repeated|star-duplicate)
      if [[ "$cursor" == "STAR-CURSOR" ]]; then
        case "$MOCK_GH_MODE" in
          star-second-page)
            printf '{"data":{"viewer":{"starredRepositories":{"nodes":[{"id":"REPO-2","nameWithOwner":"example/second","description":"Terraform tool","primaryLanguage":{"name":"HCL"},"repositoryTopics":{"nodes":[]}}],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}}\n'
            ;;
          star-repeated)
            printf '{"data":{"viewer":{"starredRepositories":{"nodes":[{"id":"REPO-2","nameWithOwner":"example/second","description":"Terraform tool","primaryLanguage":{"name":"HCL"},"repositoryTopics":{"nodes":[]}}],"pageInfo":{"hasNextPage":true,"endCursor":"STAR-CURSOR"}}}}}\n'
            ;;
          star-duplicate)
            printf '{"data":{"viewer":{"starredRepositories":{"nodes":[{"id":"REPO-1","nameWithOwner":"example/tool","description":"Terraform tool","primaryLanguage":{"name":"HCL"},"repositoryTopics":{"nodes":[]}}],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}}\n'
            ;;
        esac
      else
        printf '{"data":{"viewer":{"starredRepositories":{"nodes":[{"id":"REPO-1","nameWithOwner":"example/tool","description":"Terraform tool","primaryLanguage":{"name":"HCL"},"repositoryTopics":{"nodes":[]}}],"pageInfo":{"hasNextPage":true,"endCursor":"STAR-CURSOR"}}}}}\n'
      fi
      ;;
    *) cat "$MOCK_STAR_RESPONSE" ;;
  esac
elif [[ "$args" == *lists\(* ]]; then
  if [[ "$MOCK_GH_MODE" == "paginated" ]]; then
    if [[ "$cursor" == "LISTS-CURSOR-1" ]]; then
      printf '{"data":{"viewer":{"lists":{"nodes":[{"id":"LIST-CUSTOM","name":"Read Later"}],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":101}}}}\n'
    else
      printf '{"data":{"viewer":{"lists":{"nodes":[{"id":"LIST-OLD-MANAGED","name":"Linux / Desktop"},{"id":"LIST-DEVOPS","name":"DevOps / Infrastructure"}'
      for index in $(seq 1 98); do
        printf ',{"id":"LIST-AUX-%s","name":"Aux %s"}' "$index" "$index"
      done
      printf '],"pageInfo":{"hasNextPage":true,"endCursor":"LISTS-CURSOR-1"},"totalCount":101}}}}\n'
    fi
  elif [[ "$MOCK_GH_MODE" == "custom-only" ]]; then
    printf '{"data":{"viewer":{"lists":{"nodes":[{"id":"LIST-CUSTOM","name":"Read Later"},{"id":"LIST-DEVOPS","name":"DevOps / Infrastructure"}],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":2}}}}\n'
  elif [[ "$MOCK_GH_MODE" == "empty-item-id" ]]; then
    printf '{"data":{"viewer":{"lists":{"nodes":[{"id":"LIST-CUSTOM","name":"Read Later"},{"id":"LIST-DEVOPS","name":"DevOps / Infrastructure"}],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":2}}}}\n'
  elif [[ "$MOCK_GH_MODE" == "duplicate-items" || "$MOCK_GH_MODE" == "item-repeat" ]]; then
    printf '{"data":{"viewer":{"lists":{"nodes":[{"id":"LIST-CUSTOM","name":"Read Later"},{"id":"LIST-DEVOPS","name":"DevOps / Infrastructure"}],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":2}}}}\n'
  elif [[ "$MOCK_GH_MODE" == "duplicate-lists" ]]; then
    if [[ "$cursor" == "LIST-CURSOR" ]]; then
      printf '{"data":{"viewer":{"lists":{"nodes":[{"id":"LIST-DEVOPS","name":"DevOps / Infrastructure"}],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":2}}}}\n'
    else
      printf '{"data":{"viewer":{"lists":{"nodes":[{"id":"LIST-DEVOPS","name":"DevOps / Infrastructure"}],"pageInfo":{"hasNextPage":true,"endCursor":"LIST-CURSOR"},"totalCount":2}}}}\n'
    fi
  elif [[ "$MOCK_GH_MODE" == "list-repeat" ]]; then
    if [[ "$cursor" == "LIST-CURSOR" ]]; then
      printf '{"data":{"viewer":{"lists":{"nodes":[{"id":"LIST-CUSTOM","name":"Read Later"}],"pageInfo":{"hasNextPage":true,"endCursor":"LIST-CURSOR"},"totalCount":3}}}}\n'
    else
      printf '{"data":{"viewer":{"lists":{"nodes":[{"id":"LIST-DEVOPS","name":"DevOps / Infrastructure"}],"pageInfo":{"hasNextPage":true,"endCursor":"LIST-CURSOR"},"totalCount":3}}}}\n'
    fi
  else
    cat "$MOCK_LIST_RESPONSE"
  fi
else
  echo "Unexpected GraphQL request: $args" >&2
  exit 2
fi
MOCK_GH
chmod +x "$tmp/bin/gh"

cat > "$tmp/bin/jq" <<'MOCK_JQ'
#!/usr/bin/env bash
set -euo pipefail
args="$*"
if [[ "$MOCK_JQ_MODE" == "item-id-extraction-failure" && "$args" == *'.data.node.items.nodes[].id'* ]]; then
  echo "mock jq item extraction failure" >&2
  exit 42
fi
if [[ "$MOCK_JQ_MODE" == "list-record-extraction-failure" && "$args" == *'.data.viewer.lists.nodes[] | [.id, .name] | @tsv'* ]]; then
  echo "mock jq list extraction failure" >&2
  exit 42
fi
if [[ "$MOCK_JQ_MODE" == "repo-name-extraction-failure" && "$args" == *'.nameWithOwner | strings | ascii_downcase'* ]]; then
  echo "mock jq repository-name extraction failure" >&2
  exit 42
fi
exec "$REAL_JQ" "$@"
MOCK_JQ
chmod +x "$tmp/bin/jq"

cat > "$tmp/lists.json" <<'EOF'
{"data":{"viewer":{"lists":{"nodes":[{"id":"LIST-DEVOPS","name":"DevOps / Infrastructure"}],"pageInfo":{"hasNextPage":false,"endCursor":null},"totalCount":1}}}}
EOF
cat > "$tmp/stars.json" <<'EOF'
{"data":{"viewer":{"starredRepositories":{"nodes":[{"id":"REPO-1","nameWithOwner":"example/tool","description":"Terraform tool","primaryLanguage":{"name":"HCL"},"repositoryTopics":{"nodes":[]}}],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}}
EOF

output="$tmp/output.log"
run_organize() {
  local mode="$1" lists="$2" jq_mode=none
  shift 2
  case "$mode" in
    jq-item-failure) mode=fixture; jq_mode=item-id-extraction-failure ;;
    jq-list-failure) mode=fixture; jq_mode=list-record-extraction-failure ;;
    jq-repo-failure) mode=fixture; jq_mode=repo-name-extraction-failure ;;
  esac
  : > "$tmp/gh-calls"
  : > "$tmp/mutation-args"
  PATH="$tmp/bin:$PATH" \
    MOCK_GH_MODE="$mode" \
    MOCK_JQ_MODE="$jq_mode" \
    REAL_JQ="$REAL_JQ" \
    MOCK_GH_CALLS="$tmp/gh-calls" \
    MOCK_GH_MUTATION_ARGS="$tmp/mutation-args" \
    MOCK_LIST_RESPONSE="$lists" \
    MOCK_STAR_RESPONSE="$tmp/stars.json" \
    bash "$repo_root/scripts/organize-stars.sh" "$@" >"$output" 2>&1
}

if run_organize api-failure "$tmp/lists.json" --dry-run; then
  echo "Expected an API failure to produce a nonzero exit status" >&2
  cat "$output" >&2
  exit 1
fi
if ! grep -Fq "ERROR: failed to fetch your lists from GitHub" "$output"; then
  echo "Expected a clear list-fetch failure message" >&2
  cat "$output" >&2
  exit 1
fi
call_count=$(wc -l < "$tmp/gh-calls")
if [[ "$call_count" -ne 1 ]]; then
  echo "Expected the script to stop after its first API failure (calls=$call_count)" >&2
  cat "$output" >&2
  exit 1
fi
echo "PASS: GitHub API failures are reported and stop processing"

if run_organize list-items-failure "$tmp/lists.json" --dry-run; then
  echo "Expected list-item API failures to return nonzero" >&2
  cat "$output" >&2
  exit 1
fi
if ! grep -Fq "ERROR: failed to fetch items for list 'LIST-DEVOPS'" "$output"; then
  echo "Expected a clear list-item failure message" >&2
  cat "$output" >&2
  exit 1
fi
call_count=$(wc -l < "$tmp/gh-calls")
if [[ "$call_count" -ne 2 ]]; then
  echo "Expected processing to stop after the list-item failure (calls=$call_count)" >&2
  cat "$output" >&2
  exit 1
fi
echo "PASS: list-item API failures stop processing"

if run_organize star-failure "$tmp/lists.json" --dry-run; then
  echo "Expected starred-repository API failures to return nonzero" >&2
  cat "$output" >&2
  exit 1
fi
if ! grep -Fq "ERROR: failed to fetch starred repositories from GitHub" "$output"; then
  echo "Expected a clear starred-repository failure message" >&2
  cat "$output" >&2
  exit 1
fi
call_count=$(wc -l < "$tmp/gh-calls")
if [[ "$call_count" -ne 3 ]]; then
  echo "Expected processing to stop after the starred-repository failure (calls=$call_count)" >&2
  cat "$output" >&2
  exit 1
fi
echo "PASS: starred-repository API failures stop processing"

if run_organize graphql-failure "$tmp/lists.json" --all; then
  echo "Expected GraphQL error envelopes to fail the fetch" >&2
  cat "$output" >&2
  exit 1
fi
if ! grep -Fq "ERROR: GitHub returned invalid list data" "$output"; then
  echo "Expected GraphQL errors to be reported" >&2
  cat "$output" >&2
  exit 1
fi
if [[ -s "$tmp/mutation-args" ]]; then
  echo "A mutation ran after a GraphQL error envelope" >&2
  cat "$tmp/mutation-args" >&2
  exit 1
fi
echo "PASS: GraphQL error envelopes stop processing"

if run_organize empty-list-id "$tmp/lists.json" --all; then
  echo "Expected an empty user-list ID to be rejected" >&2
  cat "$output" >&2
  exit 1
fi
if ! grep -Fq "ERROR: GitHub returned invalid list data" "$output" || [[ -s "$tmp/mutation-args" ]]; then
  echo "Expected malformed user-list data to stop before mutation" >&2
  cat "$output" >&2
  exit 1
fi
echo "PASS: empty user-list IDs are rejected"

if run_organize empty-star-id "$tmp/lists.json" --all; then
  echo "Expected an empty starred-repository ID to be rejected" >&2
  cat "$output" >&2
  exit 1
fi
if ! grep -Fq "ERROR: GitHub returned invalid starred repository data" "$output" || [[ -s "$tmp/mutation-args" ]]; then
  echo "Expected malformed starred-repository data to stop before mutation" >&2
  cat "$output" >&2
  exit 1
fi
echo "PASS: empty starred-repository IDs are rejected"

if run_organize empty-item-id "$tmp/lists.json" --all; then
  echo "Expected an empty list-item ID to be rejected" >&2
  cat "$output" >&2
  exit 1
fi
if ! grep -Fq "invalid items for list 'LIST-CUSTOM'" "$output"; then
  echo "Expected an empty list-item ID to be reported" >&2
  cat "$output" >&2
  exit 1
fi
if [[ -s "$tmp/mutation-args" ]]; then
  echo "A mutation ran after an empty list-item ID" >&2
  cat "$tmp/mutation-args" >&2
  exit 1
fi
echo "PASS: empty list-item IDs are rejected before mutation"

if run_organize jq-item-failure "$tmp/lists.json" --all; then
  echo "Expected failed item extraction to stop before mutation" >&2
  cat "$output" >&2
  exit 1
fi
if ! grep -Fq "could not extract item IDs for list 'LIST-DEVOPS'" "$output"; then
  echo "Expected a clear item-extraction failure" >&2
  cat "$output" >&2
  exit 1
fi
if [[ -s "$tmp/mutation-args" ]]; then
  echo "A mutation ran after item extraction failed" >&2
  cat "$tmp/mutation-args" >&2
  exit 1
fi
echo "PASS: failed list-item parsing prevents mutations"

if run_organize jq-list-failure "$tmp/lists.json" --all; then
  echo "Expected failed list extraction to stop before mutation" >&2
  cat "$output" >&2
  exit 1
fi
if ! grep -Fq "could not extract user list records" "$output"; then
  echo "Expected a clear list-extraction failure" >&2
  cat "$output" >&2
  exit 1
fi
if [[ -s "$tmp/mutation-args" ]]; then
  echo "A mutation ran after list extraction failed" >&2
  cat "$tmp/mutation-args" >&2
  exit 1
fi
echo "PASS: failed list parsing prevents mutations"

if run_organize jq-repo-failure "$tmp/lists.json"; then
  echo "Expected failed repository metadata parsing to stop before mutation" >&2
  cat "$output" >&2
  exit 1
fi
if ! grep -Fq "could not normalize starred repository name" "$output"; then
  echo "Expected a clear repository-metadata failure" >&2
  cat "$output" >&2
  exit 1
fi
if [[ -s "$tmp/mutation-args" ]]; then
  echo "A mutation ran after repository metadata parsing failed" >&2
  cat "$tmp/mutation-args" >&2
  exit 1
fi
echo "PASS: failed repository metadata parsing prevents mutations"

if run_organize already-managed "$tmp/lists.json"; then
  :
else
  echo "Expected the default run to skip an already-managed repo successfully" >&2
  cat "$output" >&2
  exit 1
fi
if [[ -s "$tmp/mutation-args" ]]; then
  echo "Default mode mutated a repo already in a managed category" >&2
  cat "$tmp/mutation-args" >&2
  exit 1
fi
echo "PASS: default mode does not mutate already-managed repos"

if run_organize fixture "$tmp/lists.json"; then
  :
else
  echo "Expected a successful normal run to exit zero" >&2
  cat "$output" >&2
  exit 1
fi
item_id_count=$(grep -Fc 'itemId=REPO-1' "$tmp/mutation-args")
list_id_count=$(grep -Fc 'listIds[]=' "$tmp/mutation-args")
if [[ "$item_id_count" -ne 1 || "$list_id_count" -ne 1 ]] || ! grep -Fq 'listIds[]=LIST-DEVOPS' "$tmp/mutation-args"; then
  echo "Expected one mutation for REPO-1 with exactly LIST-DEVOPS" >&2
  cat "$tmp/mutation-args" >&2
  exit 1
fi
echo "PASS: successful normal runs exit zero and apply the computed list"

if run_organize mutation-failure "$tmp/lists.json"; then
  echo "Expected a failed mutation to produce a nonzero exit status" >&2
  cat "$output" >&2
  exit 1
fi
if ! grep -Fq "1 failed" "$output" || ! grep -Fq 'itemId=REPO-1' "$tmp/mutation-args"; then
  echo "Expected the failed mutation to be reported" >&2
  cat "$output" >&2
  exit 1
fi
echo "PASS: failed mutations are reported and return nonzero"

if run_organize paginated "$tmp/lists.json" --all; then
  :
else
  echo "Expected --all to succeed while preserving custom memberships" >&2
  cat "$output" >&2
  exit 1
fi
if ! grep -Fq 'listIds[]=LIST-CUSTOM' "$tmp/mutation-args"; then
  echo "Expected --all to preserve the unmanaged list membership" >&2
  cat "$tmp/mutation-args" >&2
  exit 1
fi
if grep -Fq 'listIds[]=LIST-OLD-MANAGED' "$tmp/mutation-args"; then
  echo "Expected --all to replace the stale managed category" >&2
  cat "$tmp/mutation-args" >&2
  exit 1
fi
if ! grep -Fq 'listIds[]=LIST-DEVOPS' "$tmp/mutation-args"; then
  echo "Expected --all to apply the new managed category" >&2
  cat "$tmp/mutation-args" >&2
  exit 1
fi
item_id_count=$(grep -Fc 'itemId=REPO-1' "$tmp/mutation-args")
actual_list_ids=$(grep -F 'listIds[]=' "$tmp/mutation-args" | sort)
expected_list_ids=$(printf '%s\n' 'listIds[]=LIST-CUSTOM' 'listIds[]=LIST-DEVOPS' | sort)
if [[ "$item_id_count" -ne 1 || "$actual_list_ids" != "$expected_list_ids" ]]; then
  echo "Expected REPO-1 to retain only its custom list plus current managed category" >&2
  cat "$tmp/mutation-args" >&2
  exit 1
fi
echo "PASS: --all preserves unmanaged lists and refreshes managed categories"

if run_organize custom-only "$tmp/lists.json"; then
  :
else
  echo "Expected the default mode to classify a repo found only in an unmanaged list" >&2
  cat "$output" >&2
  exit 1
fi
if ! grep -Fq 'listIds[]=LIST-CUSTOM' "$tmp/mutation-args" || ! grep -Fq 'listIds[]=LIST-DEVOPS' "$tmp/mutation-args"; then
  echo "Expected the default mode to preserve custom membership while adding the managed category" >&2
  cat "$tmp/mutation-args" >&2
  exit 1
fi
item_id_count=$(grep -Fc 'itemId=REPO-1' "$tmp/mutation-args")
actual_list_ids=$(grep -F 'listIds[]=' "$tmp/mutation-args" | sort)
expected_list_ids=$(printf '%s\n' 'listIds[]=LIST-CUSTOM' 'listIds[]=LIST-DEVOPS' | sort)
if [[ "$item_id_count" -ne 1 || "$actual_list_ids" != "$expected_list_ids" ]]; then
  echo "Expected one exact mutation with the custom list and managed category" >&2
  cat "$tmp/mutation-args" >&2
  exit 1
fi
echo "PASS: default mode classifies custom-only list members without removing that list"

for scenario in list-repeat duplicate-lists duplicate-items item-repeat star-repeated star-duplicate; do
  case "$scenario" in
    list-repeat) expected_error="GitHub repeated a user-list pagination cursor" ;;
    duplicate-lists) expected_error="GitHub returned a duplicate user list ID" ;;
    duplicate-items) expected_error="duplicate item ID in list 'LIST-CUSTOM'" ;;
    item-repeat) expected_error="GitHub repeated a list-item pagination cursor" ;;
    star-repeated) expected_error="GitHub repeated a starred-repository pagination cursor" ;;
    star-duplicate) expected_error="GitHub returned a duplicate starred repository ID" ;;
  esac
  if run_organize "$scenario" "$tmp/lists.json" --all; then
    echo "Expected $scenario to fail closed" >&2
    cat "$output" >&2
    exit 1
  fi
  if ! grep -Fq "$expected_error" "$output"; then
    echo "Expected $scenario to report: $expected_error" >&2
    cat "$output" >&2
    exit 1
  fi
  if [[ -s "$tmp/mutation-args" ]]; then
    echo "A mutation ran after unsafe pagination data in $scenario" >&2
    cat "$tmp/mutation-args" >&2
    exit 1
  fi
done
echo "PASS: duplicate IDs and repeated cursors stop before mutation"

if run_organize star-second-page "$tmp/lists.json"; then
  :
else
  echo "Expected the starred-repository second page to succeed" >&2
  cat "$output" >&2
  exit 1
fi
starred_item_ids=$(grep -F 'itemId=' "$tmp/mutation-args" | sort)
expected_starred_item_ids=$(printf '%s\n' 'itemId=REPO-1' 'itemId=REPO-2' | sort)
if [[ "$starred_item_ids" != "$expected_starred_item_ids" ]]; then
  echo "Expected one mutation for each repository across both star pages" >&2
  cat "$tmp/mutation-args" >&2
  exit 1
fi
starred_list_ids=$(grep -F 'listIds[]=' "$tmp/mutation-args" | sort)
expected_starred_list_ids=$(printf '%s\n' 'listIds[]=LIST-DEVOPS' 'listIds[]=LIST-DEVOPS' | sort)
if [[ "$starred_list_ids" != "$expected_starred_list_ids" ]]; then
  echo "Expected exactly one managed-list mutation for each starred repository" >&2
  cat "$tmp/mutation-args" >&2
  exit 1
fi
echo "PASS: starred-repository pagination processes both pages"
