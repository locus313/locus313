#!/usr/bin/env bash
# organize-stars.sh — Classify newly starred GitHub repos into lists.
#
# Usage:
#   ./scripts/organize-stars.sh           # process only unclassified repos
#   ./scripts/organize-stars.sh --all     # reclassify all starred repos; preserve custom lists
#   ./scripts/organize-stars.sh --dry-run # preview without making changes
#
# Requirements:
#   - GitHub CLI (gh) authenticated with 'user' scope
#     Run: gh auth refresh --scopes user
#   - jq installed

set -uo pipefail

# ---------------------------------------------------------------------------
# Arguments
# ---------------------------------------------------------------------------
DRY_RUN=false
PROCESS_ALL=false

for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=true ;;
        --all)     PROCESS_ALL=true ;;
        -h|--help)
            echo "Usage: $(basename "$0") [--all] [--dry-run]"
            echo "  --all      Reclassify all repos; preserve lists outside the classifier's categories"
            echo "  --dry-run  Preview changes without applying them"
            exit 0 ;;
        *) echo "Unknown option: $arg"; exit 1 ;;
    esac
done

# ---------------------------------------------------------------------------
# Dependencies
# ---------------------------------------------------------------------------
for cmd in gh jq; do
    command -v "$cmd" &>/dev/null || { echo "ERROR: '$cmd' is required but not found"; exit 1; }
done

# ---------------------------------------------------------------------------
# Manual overrides  (lowercase owner/repo -> list name)
# Add entries here when auto-classify gets something wrong.
# ---------------------------------------------------------------------------
declare -A MANUAL=(
    ["felax/spellactivationoverlaytextures"]="World of Warcraft"
    ["app-auto-patch/app-auto-patch"]="macOS / Apple Admin"
    ["testdasi/grafana-unraid-stack"]="Self-hosted / Homelab"
    ["community-scripts/proxmoxve"]="Self-hosted / Homelab"
    ["itflow-org/itflow"]="Self-hosted / Homelab"
    ["99designs/aws-vault"]="DevOps / Infrastructure"
    ["kamranahmedse/aws-cost-cli"]="DevOps / Infrastructure"
    ["thomaskur/m365documentation"]="Intune / Microsoft 365"
    ["locus313/notebook"]="Notes / Knowledge Base"
    ["christianlempa/cheat-sheets"]="Notes / Knowledge Base"
    ["locus313/cheat-sheets"]="Notes / Knowledge Base"
    ["twpayne/chezmoi"]="Dotfiles / Config"
    ["wei/pull"]="DevOps / Infrastructure"
    ["gam-team/gam"]="CLI Tools"
    ["googlecontainertools/distroless"]="DevOps / Infrastructure"
    ["kdemaria/kometa-config"]="Gaming / Game Servers"
    ["boredazfcuk/docker-icloudpd"]="macOS / Apple Admin"
    ["macadmins/sofa"]="macOS / Apple Admin"
    ["root3nl/supportapp"]="macOS / Apple Admin"
    ["dhowett/framework-laptop-kmod"]="Linux / Desktop"
    ["neutrinolabs/xrdp"]="Linux / Desktop"
    ["ibm/mac-ibm-migration-tool"]="macOS / Apple Admin"
    ["webadderall/recordly"]="macOS / Apple Admin"
    ["jaredc01/labstack-rack"]="Self-hosted / Homelab"
    ["stirling-tools/stirling-pdf"]="Self-hosted / Homelab"
    ["punk-security/dnsreaper"]="Security"
    ["elder-plinius/l1b3rt4s"]="AI / ML"
    ["beyondtrust/bedrock-keys-security"]="Security"
    ["dmno-dev/varlock"]="Security"
    ["androz2091/backups-bot"]="Miscellaneous"
    ["androz2091/discord-backup"]="Miscellaneous"
    ["locus313/ssh-key-sync"]="DevOps / Infrastructure"
    ["locus313/github-api-scripts"]="DevOps / Infrastructure"
    ["plesk/centos2alma"]="DevOps / Infrastructure"
    ["architecpoint/plesk-scripts"]="DevOps / Infrastructure"
    ["reviewdog/action-tflint"]="DevOps / Infrastructure"
    ["levelrmm/scripts"]="Miscellaneous"
    ["antirez/aocla"]="Miscellaneous"
    ["prowler-cloud/prowler"]="Security"
    ["anchore/grype"]="Security"
    ["basecamp/omarchy"]="Linux / Desktop"
    ["coollabsio/coolify"]="Self-hosted / Homelab"
    ["mitchmac/serverlesswp"]="Static Sites / Blogs"
    ["basecamp/kamal"]="Ruby"
    ["basecamp/once-campfire"]="Ruby"
    ["siderolabs/omni"]="DevOps / Infrastructure"
    ["goharbor/harbor"]="DevOps / Infrastructure"
    ["nwesterhausen/domain-monitor"]="CLI Tools"
    ["bootc-dev/bootc"]="Linux / Desktop"
    ["ublue-os/bazzite"]="Gaming / Game Servers"
    ["simplecontainer/smr"]="DevOps / Infrastructure"
    ["zecrypt-io/zecrypt-server"]="Self-hosted / Homelab"
    ["nicotsx/zerobyte"]="Self-hosted / Homelab"
    ["sharkord/sharkord"]="Self-hosted / Homelab"
    ["rackulalives/rackula"]="Self-hosted / Homelab"
    ["teifun2/cs-unifi-bouncer"]="Tailscale / Networking"
    ["rtk-ai/rtk"]="AI / ML"
    ["onyx-dot-app/onyx"]="AI / ML"
    ["mintoolkit/mint"]="DevOps / Infrastructure"
    ["rustfs/rustfs"]="Rust"
    ["aws-samples/aws-health-aware"]="DevOps / Infrastructure"
    ["scalecomputing/terraform-provider-hypercore"]="DevOps / Infrastructure"
    ["kestra-io/kestra"]="DevOps / Infrastructure"
    ["openobserve/openobserve"]="DevOps / Infrastructure"
    ["tibixdev/winboat"]="Windows Tools"
    ["makeplane/plane"]="Self-hosted / Homelab"
    ["logtide-dev/logtide"]="DevOps / Infrastructure"
    ["xpipe-io/xpipe"]="DevOps / Infrastructure"
    ["patchmon/patchmon"]="DevOps / Infrastructure"
    ["newtechweb/infra-gitops"]="DevOps / Infrastructure"
    ["architecpoint/infra-gitops"]="DevOps / Infrastructure"
    ["owenthereal/upterm"]="CLI Tools"
    ["trparky/bitwarden-vault-export-script"]="Windows Tools"
    ["rnbwkat/presents"]="Miscellaneous"
    ["francescobori/ngx-page-object-model"]="Miscellaneous"
    ["locus313/misc-linux-scripts"]="Linux / Desktop"
    ["pgsty/pigsty"]="Self-hosted / Homelab"
    ["corentiinth/enclosed"]="Self-hosted / Homelab"
    ["raidowl/homelab-hub"]="Self-hosted / Homelab"
    ["aws-solutions-library-samples/cloud-intelligence-dashboards-data-collection"]="DevOps / Infrastructure"
    ["mysteriumnetwork/node"]="Tailscale / Networking"
    ["davidc/subnets"]="Tailscale / Networking"
    ["greenshot/greenshot"]="Windows Tools"
    ["apple/container"]="macOS / Apple Admin"
    ["kopia/kopia"]="Self-hosted / Homelab"
    ["miantiao-me/sink"]="Self-hosted / Homelab"
    ["asheroto/winget-install"]="Windows Tools"
    ["warpdotdev/warp"]="CLI Tools"
    ["clarkemedia/email-signature-generator"]="Miscellaneous"
    ["helias/ai-notify"]="AI / ML"
    ["mattpocock/skills"]="AI / ML"
    ["architecpoint/architecpoint.com"]="Static Sites / Blogs"
    ["helias/helias.github.io"]="Static Sites / Blogs"
    ["azure/review-checklists"]="DevOps / Infrastructure"
    ["invoicerr-app/invoicerr"]="Self-hosted / Homelab"
    ["emdash-cms/emdash"]="Static Sites / Blogs"
    ["s1t5/mail-archiver"]="Self-hosted / Homelab"
    ["0x101-cyber-security/netlock-rmm"]="Self-hosted / Homelab"
)

# ---------------------------------------------------------------------------
# Globals set per-repo before calling classify functions
# ---------------------------------------------------------------------------
_NAME=""    # lowercase nameWithOwner
_DESC=""    # lowercase description
_LANG=""    # primary language name
_TOPICS=""  # newline-separated lowercase topic names

# ---------------------------------------------------------------------------
# Matching helpers — no subshells, fast bash builtins only
# ---------------------------------------------------------------------------

# Exact topic membership (safe for short words like 'ai', 'ml')
topic_in() {
    local kw
    for kw in "$@"; do
        [[ $'\n'"${_TOPICS}"$'\n' == *$'\n'"${kw}"$'\n'* ]] && return 0
    done
    return 1
}

# Topic substring match (only use for long/distinctive keywords)
topic_has() {
    local kw
    for kw in "$@"; do
        [[ "${_TOPICS}" == *"${kw}"* ]] && return 0
    done
    return 1
}

name_has() {
    local kw
    for kw in "$@"; do
        [[ "${_NAME}" == *"${kw}"* ]] && return 0
    done
    return 1
}

desc_has() {
    local kw
    for kw in "$@"; do
        [[ "${_DESC}" == *"${kw}"* ]] && return 0
    done
    return 1
}

# ---------------------------------------------------------------------------
# Primary classification — one list per repo
# ---------------------------------------------------------------------------
classify_primary() {
    [[ -v MANUAL["${_NAME}"] ]] && { echo "${MANUAL[${_NAME}]}"; return; }

    if topic_in "azerothcore" "wow" "world-of-warcraft" "trinitycore" "mangos" "wotlk" \
                "azerothcore-module" "azerothcore-lua" "azerothcore-tools" "mmorpg-server" \
       || name_has "azerothcore" "wotlk" "chromiecraft" \
       || desc_has "world of warcraft" "azerothcore" "wow private server"; then
        echo "World of Warcraft"; return; fi

    if topic_in "intune" "m365" "microsoft-365" "microsoft365" "entra" "azuread" \
                "office365" "microsoft-endpoint-manager" \
       || topic_has "intune" "microsoft365" "microsoft-365" \
       || name_has "intune" "cipp" "maester" "wintuner" "intunecd" "intuneget" \
                   "intunemonitoring" "entraexporter" "monkey365" \
       || desc_has "intune" "microsoft 365" "endpoint manager"; then
        echo "Intune / Microsoft 365"; return; fi

    if topic_in "tailscale" "headscale" "zerotier" "wireguard" \
       || name_has "tailscale" "headscale" "zerotier" "ionscale" "tsflow" "golink" \
       || desc_has "tailscale" "headscale"; then
        echo "Tailscale / Networking"; return; fi

    if topic_in "macos" "apple" "jamf" "mdm" "macadmin" "enrollment" \
       || topic_has "jamf-pro" "jamf-school" "swiftdialog" "macadmin" \
       || name_has "setup-your-mac" "installomator" "macjutsu" "desktoppr" "macos-" \
       || desc_has "macos" "jamf"; then
        echo "macOS / Apple Admin"; return; fi

    if topic_in "security" "cybersecurity" "osint" "phishing" "gitleaks" \
                "spam-filter" "spam-filtering" "dmarc" "orgleaks" "threat-hunting" "reconnaissance" \
       || topic_has "phishing-detection" "certificate-transparency" "spam-detection" \
                    "security-tools" "threat-hunting" \
       || name_has "orgleaks" "gitleaks" "testssl" "parsedmarc" "domainthreat" "certthreat" \
                   "rspamd" "mta-sts" "certmate" \
       || desc_has "dmarc" "spam filter" "phishing detection" "certificate transparency" \
                   "secrets scanning"; then
        echo "Security"; return; fi

    # Use topic_in (not topic_has) for short words 'ai' and 'ml' to avoid false matches
    if topic_in "ai" "llm" "mcp" "ollama" "openai" \
       || topic_has "machine-learning" "artificial-intelligence" "prompt-engineering" \
                    "github-copilot" "large-language-model" "deep-learning" \
                    "agent-skill" "coding-agent" "ai-design" "ai-tool" "ai-engineering" \
       || name_has "open-webui" "awesome-mcp" "awesome-copilot" "copilot-metrics" \
       || desc_has "large language model" "ai assistant" "machine learning" \
                  "agent skill" "ai agent" "coding agent"; then
        echo "AI / ML"; return; fi

    if topic_in "gaming" "game-server" \
       || topic_has "game-server" \
       || name_has "enshrouded" "minecraft" "game-server" \
       || desc_has "game server"; then
        echo "Gaming / Game Servers"; return; fi

    if topic_in "jekyll" "blog" "github-pages" "jamstack" "hugo" \
       || topic_has "jekyll-theme" "jekyll-blog" "static-site" "jekyll-site" \
       || name_has "reverie" "chirpy" ".github.io" \
       || desc_has "jekyll theme" "static site" "blog theme"; then
        echo "Static Sites / Blogs"; return; fi

    if topic_in "notes" "obsidian" "wiki" \
       || topic_has "knowledge-base" "cheat-sheet" "second-brain" "notebook" \
       || name_has "obsidian" "notebook" \
       || desc_has "cheat sheet" "knowledge base" "note-taking" "obsidian"; then
        echo "Notes / Knowledge Base"; return; fi

    if topic_in "self-hosted" "selfhosted" "homelab" "self-hosting" "unraid" \
                "proxmox" "home-assistant" "lxc" "homelab-setup" \
       || name_has "uptime-kuma" "healthchecks" "homarr" "dockge" "metube" \
                   "bitwarden/self-host" "nexterm" "kopia" "resticprofile" "pangolin" \
                   "beszel" "n8n-io/n8n" "checkcle" "wolnut" "komodo" "watchtower" "unpoller" \
       || desc_has "self-host" " homelab" "home lab"; then
        echo "Self-hosted / Homelab"; return; fi

    if topic_in "dotfiles" "chezmoi" \
       || name_has "dotfiles" "dotfile" \
       || desc_has "dotfiles"; then
        echo "Dotfiles / Config"; return; fi

    if topic_in "terraform" "ansible" "docker" "kubernetes" "ci" "cicd" "devops" \
                "infrastructure" "packer" "github-actions" "infrastructure-as-code" \
                "ops" "monitoring" "aws" "azure" "helm" "prometheus" "grafana" \
                "checkmk" "vagrant" \
       || [[ "${_LANG}" == "HCL" || "${_LANG}" == "Dockerfile" || "${_LANG}" == "YAML" ]] \
       || topic_has "terraform-provider" "ansible-role" "github-actions" "ci-cd" \
       || name_has "terraform" "ansible" "packer" "grafana" "checkmk" "check_mk" \
                   "check-mk" "infra-" "gitea" \
       || desc_has "infrastructure as code" "devops" "terraform" "ansible"; then
        echo "DevOps / Infrastructure"; return; fi

    if topic_in "cli" "terminal" \
       || topic_has "command-line-tool" "command-line" \
       || desc_has "command-line tool" "cli tool"; then
        echo "CLI Tools"; return; fi

    if topic_in "windows" "powershell" "rdp" "winget" \
       || [[ "${_LANG}" == "PowerShell" ]] \
       || name_has "dockur/windows" "winapps" \
       || desc_has "windows tool" "powershell module"; then
        echo "Windows Tools"; return; fi

    if topic_in "linux" "desktop" \
       || topic_has "linux-desktop" "arch-linux" "fedora-linux" \
       || name_has "linux" "desktop"; then
        echo "Linux / Desktop"; return; fi

    case "${_LANG}" in
        PHP)        echo "PHP";   return ;;
        Ruby)       echo "Ruby";  return ;;
        Rust)       echo "Rust";  return ;;
        Go)         echo "Go";    return ;;
    esac

    echo "Miscellaneous"
}

# ---------------------------------------------------------------------------
# Secondary classification — additional lists a repo can also appear in
# ---------------------------------------------------------------------------
classify_secondary() {
    [[ "${_LANG}" == "PowerShell" ]] && echo "PowerShell"
    [[ "${_LANG}" == "Python" ]]     && echo "Python"

    if topic_in "rspamd" "dmarc" "smartermail" "spam-filter" "spam-filtering" "spam-detection" \
       || topic_has "smartermail" "rspamd" \
       || name_has "rspamd" "smartermail" "parsedmarc" "smspamconfig" "mta-sts" \
       || desc_has "smartermail" "rspamd" "spam" "dmarc" "mail server"; then
        echo "Smartermail"; fi

    if topic_in "terraform" \
       || topic_has "terraform-provider" "terraform-module" \
       || name_has "terraform" \
       || desc_has "terraform"; then
        echo "terraform"; fi

    if topic_in "monitoring" "observability" "prometheus" "grafana" "influxdb" \
                "telegraf" "loki" "alerting" "uptime" "metrics" "logs" "traces" \
       || name_has "uptime-kuma" "healthchecks" "beszel" "checkcle" "openobserve" \
                   "grafana" "check_mk" "check-mk" "checkmk" "unpoller" "patchmon" \
       || desc_has "monitoring" "observability" "metrics collection" "uptime monitoring"; then
        echo "Monitoring"; fi

    if name_has "github-api-scripts" "github-misc-scripts" "get-user-teams-membership" \
                "wei/pull" "myoung34/docker-github-actions-runner" \
                "azerothcore/github-azerothcore" "thecybermafia/orgleaks" \
                "locus313/github-api-scripts" "joshjohanning/github-misc-scripts" \
                "terraform-import-github-organization" "copilot-metrics-viewer" "awesome-copilot" \
       || topic_in "github" "github-actions" \
       || topic_has "github-api" "github-actions" "probot" \
       || desc_has "github api" "github actions" "github organization"; then
        echo "github"; fi

    if name_has "terraform-provider-aws" "aws-vault" "aws-cost-cli" \
                "cloud-intelligence-dashboards" "aws-health-aware" \
                "terraform-aws" "terraform-module-aws" "leapp" \
       || topic_in "aws" \
       || topic_has "aws-cost" "aws-vault" "amazon-web-services" \
       || desc_has "aws" "amazon web services"; then
        echo "AWS"; fi
}

# ---------------------------------------------------------------------------
# API helpers
# ---------------------------------------------------------------------------
declare -A LIST_IDS             # list name -> list ID
declare -A MANAGED_LIST_IDS     # managed list ID -> 1
declare -A REPO_LIST_IDS        # repo ID -> newline-separated existing list IDs
declare -A CLASSIFIED_IDS       # repo ID -> 1 when in a managed category
CLASSIFIED_COUNT=0

# Keep this set aligned with classify_primary(), classify_secondary(), and MANUAL.
is_managed_list_name() {
    case "$1" in
        "World of Warcraft"|"Intune / Microsoft 365"|"Tailscale / Networking"|\
        "macOS / Apple Admin"|"Security"|"AI / ML"|"Gaming / Game Servers"|\
        "Static Sites / Blogs"|"Notes / Knowledge Base"|"Self-hosted / Homelab"|\
        "Dotfiles / Config"|"DevOps / Infrastructure"|"CLI Tools"|"Windows Tools"|\
        "Linux / Desktop"|"PHP"|"Ruby"|"Rust"|"Go"|"Miscellaneous"|\
        "PowerShell"|"Python"|"Smartermail"|"terraform"|"Monitoring"|"github"|"AWS")
            return 0 ;;
        *) return 1 ;;
    esac
}

record_list_membership() {
    local repo_id="$1" list_id="$2" existing
    existing="${REPO_LIST_IDS[$repo_id]-}"
    if [[ -n "$existing" ]]; then
        REPO_LIST_IDS["$repo_id"]="${existing}"$'\n'"${list_id}"
    else
        REPO_LIST_IDS["$repo_id"]="$list_id"
    fi
    if [[ -v MANAGED_LIST_IDS["$list_id"] && ! -v CLASSIFIED_IDS["$repo_id"] ]]; then
        CLASSIFIED_IDS["$repo_id"]=1
        CLASSIFIED_COUNT=$((CLASSIFIED_COUNT + 1))
    fi
}

fetch_list_items() {
    local list_id="$1" cursor="" after="null" has_next="true"
    local result page_total total_count=-1 page_count fetched_count=0 repo_id item_records
    local -A seen_items=() seen_cursors=()

    while [[ "$has_next" == "true" ]]; do
        result=$(gh api graphql \
            -f query='query($listId: ID!, $after: String) {
              node(id: $listId) {
                ... on UserList {
                  items(first: 100, after: $after) {
                    nodes { ... on Repository { id } }
                    pageInfo { hasNextPage endCursor }
                    totalCount
                  }
                }
              }
            }' \
            -F "listId=${list_id}" \
            -F "after=${after}") || {
            printf "\nERROR: failed to fetch items for list '%s' from GitHub\n" "$list_id" >&2
            return 1
        }
        jq -e '((.errors // []) | length == 0) and (.data.node.items.nodes | type == "array") and (.data.node.items.pageInfo.hasNextPage | type == "boolean") and (.data.node.items.totalCount | type == "number") and all(.data.node.items.nodes[]; (.id | type == "string") and (.id | length > 0))' <<< "$result" >/dev/null || {
            printf "\nERROR: GitHub returned invalid items for list '%s'\n" "$list_id" >&2
            return 1
        }

        page_total=$(jq -r '.data.node.items.totalCount' <<< "$result") || return 1
        if [[ "$total_count" -eq -1 ]]; then
            total_count="$page_total"
        elif [[ "$page_total" -ne "$total_count" ]]; then
            printf "\nERROR: GitHub returned inconsistent item totals for list '%s'\n" "$list_id" >&2
            return 1
        fi
        item_records=$(jq -r '.data.node.items.nodes[].id' <<< "$result") || {
            printf "\nERROR: could not extract item IDs for list '%s'\n" "$list_id" >&2
            return 1
        }
        page_count=0
        while IFS= read -r repo_id; do
            [[ -z "$repo_id" ]] && continue
            if [[ -v seen_items["$repo_id"] ]]; then
                printf "\nERROR: duplicate item ID in list '%s'\n" "$list_id" >&2
                return 1
            fi
            seen_items["$repo_id"]=1
            record_list_membership "$repo_id" "$list_id"
            page_count=$((page_count + 1))
        done <<< "$item_records"

        fetched_count=$((fetched_count + page_count))
        has_next=$(jq -r '.data.node.items.pageInfo.hasNextPage' <<< "$result") || return 1
        cursor=$(jq -r '.data.node.items.pageInfo.endCursor // ""' <<< "$result") || return 1
        if [[ "$has_next" == "true" ]]; then
            [[ -n "$cursor" ]] || {
                printf "\nERROR: GitHub omitted the list-item pagination cursor for '%s'\n" "$list_id" >&2
                return 1
            }
            if [[ -v seen_cursors["$cursor"] ]]; then
                printf "\nERROR: GitHub repeated a list-item pagination cursor for '%s'\n" "$list_id" >&2
                return 1
            fi
            seen_cursors["$cursor"]=1
            after="$cursor"
        fi
    done

    if [[ "$fetched_count" -ne "$total_count" ]]; then
        printf "\nERROR: fetched %d of %d items for list '%s'\n" "$fetched_count" "$total_count" "$list_id" >&2
        return 1
    fi
}

fetch_lists() {
    printf "Fetching your lists..." >&2
    local after="null" cursor="" has_next="true" result page_total total_count=-1 page_count
    local list_id list_name list_count=0 list_records
    local -A seen_list_ids=() seen_list_names=() seen_cursors=()
    CLASSIFIED_COUNT=0

    while [[ "$has_next" == "true" ]]; do
        result=$(gh api graphql \
            -f query='query($after: String) {
              viewer {
                lists(first: 100, after: $after) {
                  nodes { id name }
                  pageInfo { hasNextPage endCursor }
                  totalCount
                }
              }
            }' \
            -F "after=${after}") || {
            printf "\nERROR: failed to fetch your lists from GitHub\n" >&2
            return 1
        }
        jq -e '((.errors // []) | length == 0) and (.data.viewer.lists.nodes | type == "array") and (.data.viewer.lists.pageInfo.hasNextPage | type == "boolean") and (.data.viewer.lists.totalCount | type == "number") and all(.data.viewer.lists.nodes[]; (.id | type == "string" and length > 0) and (.name | type == "string" and length > 0))' <<< "$result" >/dev/null || {
            printf "\nERROR: GitHub returned invalid list data\n" >&2
            return 1
        }

        page_total=$(jq -r '.data.viewer.lists.totalCount' <<< "$result") || return 1
        if [[ "$total_count" -eq -1 ]]; then
            total_count="$page_total"
        elif [[ "$page_total" -ne "$total_count" ]]; then
            printf "\nERROR: GitHub returned inconsistent list totals\n" >&2
            return 1
        fi
        list_records=$(jq -r '.data.viewer.lists.nodes[] | [.id, .name] | @tsv' <<< "$result") || {
            printf "\nERROR: could not extract user list records from GitHub response\n" >&2
            return 1
        }
        page_count=0
        while IFS=$'\t' read -r list_id list_name; do
            [[ -z "$list_id" && -z "$list_name" ]] && continue
            if [[ -v seen_list_ids["$list_id"] ]]; then
                printf "\nERROR: GitHub returned a duplicate user list ID\n" >&2
                return 1
            fi
            if [[ -v seen_list_names["$list_name"] ]]; then
                printf "\nERROR: GitHub returned a duplicate user list name '%s'\n" "$list_name" >&2
                return 1
            fi
            seen_list_ids["$list_id"]=1
            seen_list_names["$list_name"]=1
            LIST_IDS["$list_name"]="$list_id"
            if is_managed_list_name "$list_name"; then
                MANAGED_LIST_IDS["$list_id"]=1
            fi
            page_count=$((page_count + 1))
            fetch_list_items "$list_id" || return 1
        done <<< "$list_records"

        list_count=$((list_count + page_count))
        has_next=$(jq -r '.data.viewer.lists.pageInfo.hasNextPage' <<< "$result") || return 1
        cursor=$(jq -r '.data.viewer.lists.pageInfo.endCursor // ""' <<< "$result") || return 1
        if [[ "$has_next" == "true" ]]; then
            [[ -n "$cursor" ]] || {
                printf "\nERROR: GitHub omitted the list pagination cursor\n" >&2
                return 1
            }
            if [[ -v seen_cursors["$cursor"] ]]; then
                printf "\nERROR: GitHub repeated a user-list pagination cursor\n" >&2
                return 1
            fi
            seen_cursors["$cursor"]=1
            after="$cursor"
        fi
    done

    if [[ "$list_count" -ne "$total_count" ]]; then
        printf "\nERROR: fetched %d of %d user lists\n" "$list_count" "$total_count" >&2
        return 1
    fi
    printf " %d lists, %d repos already classified\n" "$list_count" "$CLASSIFIED_COUNT" >&2
}

STARRED_FILE=""
cleanup() {
    if [[ -n "$STARRED_FILE" ]]; then
        rm -f "$STARRED_FILE"
    fi
}
trap cleanup EXIT

fetch_starred() {
    printf "Fetching starred repos..." >&2
    STARRED_FILE=$(mktemp) || { printf "\nERROR: could not create temporary starred-repository file\n" >&2; return 1; }
    local cursor="" after="null" has_next="true" count=0 result star_records page_count repo_json repo_id
    local -A seen_starred_ids=() seen_cursors=()

    while [[ "$has_next" == "true" ]]; do
        result=$(gh api graphql \
            -f query='query($after: String) {
              viewer {
                starredRepositories(first: 100, after: $after) {
                  nodes {
                    id nameWithOwner description
                    primaryLanguage { name }
                    repositoryTopics(first: 15) { nodes { topic { name } } }
                  }
                  pageInfo { hasNextPage endCursor }
                }
              }
            }' \
            -F "after=${after}") || {
            printf "\nERROR: failed to fetch starred repositories from GitHub\n" >&2
            return 1
        }
        jq -e '((.errors // []) | length == 0) and (.data.viewer.starredRepositories.nodes | type == "array") and (.data.viewer.starredRepositories.pageInfo.hasNextPage | type == "boolean") and all(.data.viewer.starredRepositories.nodes[]; (.id | type == "string" and length > 0) and (.nameWithOwner | type == "string" and length > 0) and ((.description == null) or (.description | type == "string")) and ((.primaryLanguage == null) or (.primaryLanguage | type == "object")) and (.repositoryTopics.nodes | type == "array") and all(.repositoryTopics.nodes[]; (.topic.name | type == "string")))' <<< "$result" >/dev/null || {
            printf "\nERROR: GitHub returned invalid starred repository data\n" >&2
            return 1
        }
        star_records=$(jq -c '.data.viewer.starredRepositories.nodes[]' <<< "$result") || {
            printf "\nERROR: could not extract starred repository records\n" >&2
            return 1
        }
        page_count=0
        while IFS= read -r repo_json; do
            [[ -z "$repo_json" ]] && continue
            repo_id=$(jq -er '.id | strings' <<< "$repo_json") || {
                printf "\nERROR: could not extract starred repository ID\n" >&2
                return 1
            }
            if [[ -v seen_starred_ids["$repo_id"] ]]; then
                printf "\nERROR: GitHub returned a duplicate starred repository ID\n" >&2
                return 1
            fi
            seen_starred_ids["$repo_id"]=1
            printf '%s\n' "$repo_json" >> "$STARRED_FILE" || return 1
            page_count=$((page_count + 1))
        done <<< "$star_records"
        count=$((count + page_count))
        has_next=$(jq -r '.data.viewer.starredRepositories.pageInfo.hasNextPage' <<< "$result") || return 1
        cursor=$(jq -r '.data.viewer.starredRepositories.pageInfo.endCursor // ""' <<< "$result") || return 1
        if [[ "$has_next" == "true" ]]; then
            [[ -n "$cursor" ]] || {
                printf "\nERROR: GitHub omitted the starred-repository pagination cursor\n" >&2
                return 1
            }
            if [[ -v seen_cursors["$cursor"] ]]; then
                printf "\nERROR: GitHub repeated a starred-repository pagination cursor\n" >&2
                return 1
            fi
            seen_cursors["$cursor"]=1
            after="$cursor"
        fi
    done

    printf " %d starred repos\n" "$count" >&2
}

apply_lists() {
    local repo_id="$1"; shift
    local args=("-F" "itemId=${repo_id}")
    local lid
    for lid in "$@"; do
        args+=("-F" "listIds[]=${lid}")
    done
    gh api graphql \
        -f query='mutation($itemId: ID!, $listIds: [ID!]!) {
          updateUserListsForItem(input: {itemId: $itemId, listIds: $listIds}) {
            lists { name }
          }
        }' \
        "${args[@]}" > /dev/null 2>&1
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
main() {
    fetch_lists || return 1
    fetch_starred || return 1

    local total=0 processed=0 success=0 errors=0 skipped=0

    while IFS= read -r repo_json; do
        (( ++total ))
        local repo_id repo_name
        repo_id=$(jq -er '.id | strings' <<< "$repo_json") || {
            printf "ERROR: could not extract a starred repository ID\n" >&2
            return 1
        }

        if [[ "$PROCESS_ALL" == "false" && -v CLASSIFIED_IDS["$repo_id"] ]]; then
            continue
        fi
        (( ++processed ))

        repo_name=$(jq -er '.nameWithOwner | strings' <<< "$repo_json") || {
            printf "ERROR: invalid starred repository name for %s\n" "$repo_id" >&2
            return 1
        }
        _NAME=$(jq -er '.nameWithOwner | strings | ascii_downcase' <<< "$repo_json") || {
            printf "ERROR: could not normalize starred repository name for %s\n" "$repo_id" >&2
            return 1
        }
        _DESC=$(jq -er '(.description // "") | strings | ascii_downcase' <<< "$repo_json") || {
            printf "ERROR: invalid starred repository description for %s\n" "$repo_id" >&2
            return 1
        }
        _LANG=$(jq -er '(.primaryLanguage.name // "") | strings' <<< "$repo_json") || {
            printf "ERROR: invalid starred repository language for %s\n" "$repo_id" >&2
            return 1
        }
        _TOPICS=$(jq -er '[.repositoryTopics.nodes[]?.topic.name | strings | ascii_downcase] | join("\n")' <<< "$repo_json") || {
            printf "ERROR: invalid starred repository topics for %s\n" "$repo_id" >&2
            return 1
        }

        local prim prim_id
        prim=$(classify_primary)
        prim_id="${LIST_IDS["$prim"]-}"

        if [[ -z "$prim_id" ]]; then
            printf "  ? %-52s → '%s' (list not found)\n" \
                "$repo_name" "$prim"
            (( ++skipped ))
            continue
        fi

        # Collect all list IDs (primary + secondary), deduplicated
        local -A seen=(["$prim_id"]=1)
        local all_ids=("$prim_id")
        local labels="$prim"
        while IFS= read -r sec; do
            [[ -z "$sec" ]] && continue
            local sec_id="${LIST_IDS["$sec"]-}"
            if [[ -n "$sec_id" && ! -v seen["$sec_id"] ]]; then
                all_ids+=("$sec_id")
                seen["$sec_id"]=1
                labels+=" + $sec"
            fi
        done < <(classify_secondary)

        local existing_list_id
        while IFS= read -r existing_list_id; do
            [[ -z "$existing_list_id" ]] && continue
            if [[ ! -v MANAGED_LIST_IDS["$existing_list_id"] && ! -v seen["$existing_list_id"] ]]; then
                all_ids+=("$existing_list_id")
                seen["$existing_list_id"]=1
            fi
        done <<< "${REPO_LIST_IDS[$repo_id]-}"

        local display_name="$repo_name"

        if [[ "$DRY_RUN" == "true" ]]; then
            printf "  → %-52s [%s]\n" "$display_name" "$labels"
            (( ++success ))
        else
            if apply_lists "$repo_id" "${all_ids[@]}"; then
                printf "  ✓ %-52s [%s]\n" "$display_name" "$labels"
                (( ++success ))
            else
                printf "  ✗ %-52s\n" "$display_name"
                (( ++errors ))
            fi
        fi
    done < "$STARRED_FILE"

    printf "\n"
    if (( processed == 0 )); then
        printf "Nothing to do — all %d starred repos are already in lists.\n" "$total"
        return
    fi

    local prefix=""
    [[ "$DRY_RUN" == "true" ]] && prefix="[DRY RUN] "
    printf "%s%d/%d repos processed: %d classified" "$prefix" "$processed" "$total" "$success"
    (( errors > 0  )) && printf ", %d failed"  "$errors"
    (( skipped > 0 )) && printf ", %d skipped" "$skipped"
    printf "\n"
    if [[ "$DRY_RUN" == "true" ]]; then
        printf "Run without --dry-run to apply changes.\n"
    fi
    if (( errors > 0 )); then
        return 1
    fi
    return 0
}

main
