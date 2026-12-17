#!/usr/bin/env bash

documentation_file() {
    case "$1" in
        */AGENTS.md|*/DESIGN.md|*/README.md|*/TODO.md|*/CLAUDE.md|*.pdf|*/icon-theme.cache) return 0 ;;
    esac
    return 1
}

component_for() {
    local path="$1" rest name
    case "$path" in
        .config/*)
            rest=${path#.config/}
            printf '%s\n' "${rest%%/*}"
            ;;
        .local/scripts/*) printf '%s\n' scripts ;;
        .local/share/icons/croissant/*) printf '%s\n' icons ;;
        .local/share/themes/*) printf '%s\n' themes ;;
        .local/share/applications/*) printf '%s\n' applications ;;
        .*)
            name=${path##*/}
            printf '%s\n' "${name#.}"
            ;;
        *) printf '%s\n' "${path%%/*}" ;;
    esac
}

detect_profile() {
    if [ -n "${DOTFILES_PROFILE:-}" ]; then
        printf '%s\n' "$DOTFILES_PROFILE"
        return
    fi

    if [ ! -r /etc/os-release ]; then
        echo "Cannot select a dotfiles profile: /etc/os-release is missing." >&2
        return 1
    fi

    # shellcheck disable=SC1091
    source /etc/os-release
    case "${ID,,}" in
        arch) printf '%s\n' arch-hyprland ;;
        linuxmint) printf '%s\n' mint-xfce ;;
        *)
            echo "No dotfiles profile for ${PRETTY_NAME:-$ID}. Use --profile." >&2
            return 1
            ;;
    esac
}

usage() {
    cat <<'EOF'
Usage: apply-config [--dry-run] [--profile PROFILE] [--force] [COMPONENT|RELATIVE_PATH ...]
       capture-config [--profile PROFILE] [--force] [COMPONENT|RELATIVE_PATH ...]

Apply common files followed by PROFILE, or capture live changes into the layer
that owns them. PROFILE defaults to the detected distribution. Components are
top-level configuration names such as quickshell, hypr, i3, or scripts. Paths
are relative to the home directory, such as .config/hypr/init.lua. Changes that
diverge from the last synchronized copy stop the entire operation unless
--force is supplied.

With --dry-run, apply-config checks for conflicts and lists file operations
without changing files or deployment state.
EOF
}

selected() {
    local component="$1" relative="$2" filter
    [ "${#FILTERS[@]}" -eq 0 ] && return 0
    for filter in "${FILTERS[@]}"; do
        { [ "$filter" = "$component" ] || [ "$filter" = "$relative" ]; } && return 0
    done
    return 1
}

mark_seen() {
    local component="$1" relative="$2" filter
    for filter in "${FILTERS[@]}"; do
        if [ "$filter" = "$component" ] || [ "$filter" = "$relative" ]; then
            SEEN["$filter"]=1
        fi
    done
}

validate_filters() {
    local profile="$1" filter failed=0
    for filter in "${FILTERS[@]}"; do
        if [ -z "${SEEN[$filter]+x}" ]; then
            echo "✗ $filter: not managed by profile $profile"
            failed=1
        fi
    done
    [ "$failed" -eq 0 ]
}

guard_file() {
    local label="$1" source="$2" destination="$3" expected_hash="$4"
    [ -e "$destination" ] || return 0
    cmp -s "$source" "$destination" && return 0
    [ -n "$expected_hash" ] && [ "$(file_hash "$destination")" = "$expected_hash" ] && return 0

    echo "✗ $label: the destination differs from the last synchronized copy."
    echo "  Reconcile both versions before retrying, or pass --force to discard the destination."
    return 1
}

file_hash() {
    sha256sum "$1" | awk '{print $1}'
}


hash_selected_sources() {
    local sources_name="$1" hashes_name="$2"
    local -n source_map="$sources_name" hashes="$hashes_name"
    local -A relative_for_source=()
    local -a paths=()
    local relative source component record hash

    for relative in "${!source_map[@]}"; do
        component=$(component_for "$relative")
        selected "$component" "$relative" || continue
        source=${source_map[$relative]}
        paths+=("$source")
        relative_for_source["$source"]="$relative"
    done

    [ "${#paths[@]}" -eq 0 ] && return 0

    while IFS= read -r -d '' record; do
        hash=${record%% *}
        source=${record#*  }
        relative=${relative_for_source[$source]}
        hashes["$relative"]="$hash"
    done < <(sha256sum --zero -- "${paths[@]}")
}

# Files an application rewrites itself (btop.conf, ...) are listed one per line
# in apply-config-ignore at the repository root, as paths relative to the home
# directory. They are copied once, when missing, and from then on are never
# compared, overwritten, removed, recorded or captured.
load_seed_only() {
    local repo_root="$1" seed_name="$2" line
    local -n seed="$seed_name"
    local file="$repo_root/apply-config-ignore"
    [ -r "$file" ] || return 0
    while IFS= read -r line || [ -n "$line" ]; do
        line=${line%%#*}
        line=$(printf '%s' "$line" | awk '{$1=$1; print}')
        [ -n "$line" ] && seed["$line"]=1
    done < "$file"
}

collect_layer() {
    local root="$1" layer="$2" sources_name="$3" layers_name="$4"
    local -n layer_sources="$sources_name" layer_names="$layers_name"
    local layer_root="$root/home/$layer" source relative
    [ -d "$layer_root" ] || return 0

    while IFS= read -r -d '' source; do
        relative=${source#"$layer_root/"}
        documentation_file "$relative" && continue
        layer_sources["$relative"]="$source"
        layer_names["$relative"]="$layer"
    done < <(find "$layer_root" -type f -print0 | sort -z)
}

load_state() {
    local file="$1" state_name="$2" relative hash
    local -n state="$state_name"
    [ -r "$file" ] || return 0
    while IFS=$'\t' read -r relative hash; do
        [ -n "$relative" ] && [ -n "$hash" ] && state["$relative"]="$hash"
    done < "$file"
}

write_state() {
    local file="$1" state_name="$2" state_dir relative temporary
    local -n state="$state_name"
    state_dir=$(dirname "$file")
    mkdir -p "$state_dir"
    temporary=$(mktemp "$state_dir/.deployed-files.XXXXXX")
    for relative in "${!state[@]}"; do
        printf '%s\t%s\n' "$relative" "${state[$relative]}"
    done | sort >"$temporary"
    mv "$temporary" "$file"
}

deployed_file_matches() {
    local source="$1" destination="$2"
    cmp -s "$source" "$destination" && { [ ! -x "$source" ] || [ -x "$destination" ]; }
}

run_deploy() {
    local repo_root="$1" profile="$2" state_file="$3" dry_run="$4"
    local -A sources=() layers=() previous=() next=() source_hashes=() seed_only=() left_alone=()
    local relative source destination component action failed=0

    collect_layer "$repo_root" common sources layers
    collect_layer "$repo_root" "$profile" sources layers
    load_seed_only "$repo_root" seed_only
    load_state "$state_file" previous
    for relative in "${!seed_only[@]}"; do
        unset 'previous[$relative]'
        [ -n "${sources[$relative]+x}" ] && [ -e "$HOME/$relative" ] && left_alone["$relative"]=1
    done
    for relative in "${!previous[@]}"; do
        next["$relative"]="${previous[$relative]}"
    done

    for relative in "${!sources[@]}"; do
        component=$(component_for "$relative")
        selected "$component" "$relative" || continue
        mark_seen "$component" "$relative"
        [ -n "${left_alone[$relative]+x}" ] && continue
        source=${sources[$relative]}
        destination="$HOME/$relative"
        if [ "$FORCE" -ne 1 ] && ! guard_file "$component: $relative" "$source" "$destination" "${previous[$relative]-}"; then
            failed=1
        fi
    done

    for relative in "${!previous[@]}"; do
        [ -n "${sources[$relative]+x}" ] && continue
        component=$(component_for "$relative")
        selected "$component" "$relative" || continue
        mark_seen "$component" "$relative"
        destination="$HOME/$relative"
        [ -e "$destination" ] || continue
        if [ "$FORCE" -ne 1 ] && [ "$(file_hash "$destination")" != "${previous[$relative]}" ]; then
            echo "✗ $component: $relative was changed outside the repository."
            echo "  Pass --force to remove the file created by an earlier deployment."
            failed=1
        fi
    done

    validate_filters "$profile" || failed=1
    [ "$failed" -eq 0 ] || return 1

    if [ "$dry_run" -eq 1 ]; then
        local -a plan=()
        for relative in "${!sources[@]}"; do
            component=$(component_for "$relative")
            selected "$component" "$relative" || continue
            destination="$HOME/$relative"
            if [ -n "${left_alone[$relative]+x}" ]; then
                action=skip
            elif [ ! -e "$destination" ]; then
                action=create
            elif deployed_file_matches "${sources[$relative]}" "$destination"; then
                action=keep
            else
                action=update
            fi
            plan+=("$action $relative")
        done
        for relative in "${!previous[@]}"; do
            [ -n "${sources[$relative]+x}" ] && continue
            component=$(component_for "$relative")
            selected "$component" "$relative" || continue
            [ -e "$HOME/$relative" ] || continue
            plan+=("remove $relative")
        done
        if [ "${#plan[@]}" -gt 0 ]; then
            printf '%s\n' "${plan[@]}" | LC_ALL=C sort -k 2
        fi
        return 0
    fi

    hash_selected_sources sources source_hashes

    for relative in "${!sources[@]}"; do
        component=$(component_for "$relative")
        selected "$component" "$relative" || continue
        [ -n "${left_alone[$relative]+x}" ] && continue
        source=${sources[$relative]}
        destination="$HOME/$relative"
        mkdir -p "$(dirname "$destination")"
        if ! deployed_file_matches "$source" "$destination"; then
            rsync -a --ignore-times -- "$source" "$destination"
        fi
        if ! deployed_file_matches "$source" "$destination"; then
            echo "✗ $component: $relative was not copied correctly." >&2
            return 1
        fi
        if [ -n "${seed_only[$relative]+x}" ]; then
            echo "✓ $component: $relative (${layers[$relative]}, copied once: the application owns it)"
        else
            next["$relative"]="${source_hashes[$relative]}"
            echo "✓ $component: $relative (${layers[$relative]})"
        fi
    done

    for relative in "${!previous[@]}"; do
        [ -n "${sources[$relative]+x}" ] && continue
        component=$(component_for "$relative")
        selected "$component" "$relative" || continue
        destination="$HOME/$relative"
        if [ ! -e "$destination" ]; then
            unset 'next[$relative]'
            continue
        fi
        rm -f -- "$destination"
        unset 'next[$relative]'
        echo "✓ removed $component: $relative"
    done

    write_state "$state_file" next
}

run_capture() {
    local repo_root="$1" profile="$2" state_file="$3"
    local -A sources=() layers=() previous=() next=() seed_only=()
    local relative source destination component failed=0

    collect_layer "$repo_root" common sources layers
    collect_layer "$repo_root" "$profile" sources layers
    load_seed_only "$repo_root" seed_only
    load_state "$state_file" previous
    for relative in "${!seed_only[@]}"; do
        unset 'previous[$relative]'
    done
    for relative in "${!previous[@]}"; do
        next["$relative"]="${previous[$relative]}"
    done

    for relative in "${!sources[@]}"; do
        component=$(component_for "$relative")
        selected "$component" "$relative" || continue
        mark_seen "$component" "$relative"
        [ -n "${seed_only[$relative]+x}" ] && continue
        source="$HOME/$relative"
        destination=${sources[$relative]}
        [ -e "$source" ] || continue
        if [ "$FORCE" -ne 1 ] && ! guard_file "$component: $relative" "$source" "$destination" "${previous[$relative]-}"; then
            failed=1
        fi
    done

    validate_filters "$profile" || failed=1
    [ "$failed" -eq 0 ] || return 1

    for relative in "${!sources[@]}"; do
        component=$(component_for "$relative")
        selected "$component" "$relative" || continue
        [ -n "${seed_only[$relative]+x}" ] && continue
        source="$HOME/$relative"
        destination=${sources[$relative]}
        [ -e "$source" ] || continue
        rsync -a "$source" "$destination"
        if ! cmp -s "$source" "$destination"; then
            echo "✗ $component: $relative was not captured correctly." >&2
            return 1
        fi
        next["$relative"]=$(file_hash "$source")
        echo "✓ $component: $relative (${layers[$relative]})"
    done

    write_state "$state_file" next
}

run_managed_home() {
    local direction="$1" repo_root="$2" profile="" state_file dry_run=0
    shift 2

    FORCE=0
    FILTERS=()
    declare -gA SEEN=()
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --force) FORCE=1 ;;
            --dry-run)
                if [ "$direction" != deploy ]; then
                    echo "--dry-run is available for apply-config only." >&2
                    return 2
                fi
                dry_run=1
                ;;
            --profile)
                shift
                [ "$#" -gt 0 ] || { echo "--profile needs a value." >&2; return 2; }
                profile="$1"
                ;;
            -h|--help) usage; return 0 ;;
            --*) echo "Unknown option: $1" >&2; usage >&2; return 2 ;;
            *) FILTERS+=("$1") ;;
        esac
        shift
    done

    profile=${profile:-$(detect_profile)} || return 1
    if [ ! -d "$repo_root/home/$profile" ]; then
        echo "Unknown profile: $profile" >&2
        return 2
    fi

    state_file="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/deployed-files/$profile"
    case "$direction" in
        deploy) run_deploy "$repo_root" "$profile" "$state_file" "$dry_run" ;;
        capture) run_capture "$repo_root" "$profile" "$state_file" ;;
        *) echo "Unknown managed-home direction: $direction" >&2; return 2 ;;
    esac
}
