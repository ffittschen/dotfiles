function git-cleanup-merged --description "Delete local branches whose PRs have been squash-merged"
    argparse f/force d/dry-run -- $argv
    or return

    if not git rev-parse --git-dir &>/dev/null
        echo "git-cleanup-merged: not inside a git repository" >&2
        return 1
    end

    if not command -q gh
        echo "git-cleanup-merged: gh CLI is required (https://cli.github.com)" >&2
        return 1
    end

    # Prune stale remote tracking refs
    git fetch --prune &>/dev/null

    set -l repo_url (gh repo view --json url --jq '.url' 2>/dev/null)
    set -l current_branch (git rev-parse --abbrev-ref HEAD)

    # Collect branches checked out in worktrees
    set -l worktree_branches
    for line in (git worktree list --porcelain 2>/dev/null)
        if string match -q "branch refs/heads/*" $line
            set -a worktree_branches (string replace "branch refs/heads/" "" $line)
        end
    end

    set -l all_branches (git for-each-ref --format='%(refname:short)' refs/heads/)
    set -l branch_count (count $all_branches)
    echo "Scanning $branch_count local branch(es)..."

    # Build local set of remote branches from pruned tracking refs.
    # Replaces an `git ls-remote` network call per branch.
    set -l remote_branches (git for-each-ref --format='%(refname:short)' refs/remotes/origin/ | string replace -r '^origin/' '')

    # Fetch merged PRs in a single call and build parallel lookup arrays.
    # Replaces a `gh pr list --head <branch>` network call per branch.
    echo "Fetching merged PRs from GitHub..."
    set -l merged_branches
    set -l merged_numbers
    for entry in (gh pr list --state merged --limit 1000 --json number,headRefName --jq '.[] | "\(.number) \(.headRefName)"' 2>/dev/null)
        set -l parts (string split -m 1 ' ' -- $entry)
        set -a merged_numbers $parts[1]
        set -a merged_branches $parts[2]
    end

    set -l branches_to_delete
    set -l branch_pr_numbers
    set -l kept_branches
    set -l kept_reasons

    for branch in $all_branches
        # Skip main
        if test "$branch" = main
            set -a kept_branches "$branch"
            set -a kept_reasons "default branch"
            continue
        end

        # Skip current branch
        if test "$branch" = "$current_branch"
            set -a kept_branches "$branch"
            set -a kept_reasons "currently checked out"
            continue
        end

        # Skip worktree branches
        if contains -- "$branch" $worktree_branches
            set -a kept_branches "$branch"
            set -a kept_reasons "checked out in worktree"
            continue
        end

        # Skip if remote branch still exists
        if contains -- "$branch" $remote_branches
            set -a kept_branches "$branch"
            set -a kept_reasons "remote branch still exists"
            continue
        end

        # Look up merged PR from bulk result
        set -l idx (contains -i -- "$branch" $merged_branches)
        if test -n "$idx"
            set -a branches_to_delete "$branch"
            set -a branch_pr_numbers $merged_numbers[$idx]
        else
            set -a kept_branches "$branch"
            set -a kept_reasons "no merged PR found"
        end
    end

    echo ""

    set -l del_count (count $branches_to_delete)

    if test $del_count -eq 0
        echo "No branches to clean up."
    else
        echo "Branches to delete:"
        for i in (seq $del_count)
            echo "  $branches_to_delete[$i] ($repo_url/pull/$branch_pr_numbers[$i])"
        end

        if set -q _flag_force
            echo ""
            for i in (seq $del_count)
                git branch -D "$branches_to_delete[$i]" &>/dev/null
            end
            echo "Deleted $del_count branch(es)."
        else if not set -q _flag_dry_run
            echo ""
            set -l selected_branches
            if command -q fzf
                set -l picked (printf '%s\n' $branches_to_delete | fzf \
                    --multi \
                    --prompt "Delete> " \
                    --header "TAB toggle · ENTER confirm · ESC abort — all pre-selected" \
                    --bind 'load:select-all' \
                    --bind 'ctrl-d:preview-half-page-down,ctrl-u:preview-half-page-up' \
                    --height 80% \
                    --reverse \
                    --preview 'git log --color=always --format="%C(auto)%h %C(dim)%cd %C(cyan)%an%C(reset) %s" --date=format:"%Y-%m-%d %H:%M" -20 {} --' \
                    --preview-window=right:60%)
                set selected_branches $picked
            else
                read -l -P "Delete these $del_count branch(es)? [y/N] " confirm
                if test "$confirm" = y -o "$confirm" = Y
                    set selected_branches $branches_to_delete
                end
            end

            set -l sel_count (count $selected_branches)
            if test $sel_count -eq 0
                echo "Aborted."
            else
                for branch in $selected_branches
                    git branch -D "$branch" &>/dev/null
                end
                echo "Deleted $sel_count branch(es)."
            end
        end
    end

    if test (count $kept_branches) -gt 0
        echo ""
        echo "Branches to keep:"
        for i in (seq (count $kept_branches))
            echo "  $kept_branches[$i] ($kept_reasons[$i])"
        end
    end
end
