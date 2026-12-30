function cw --description "Change to a git worktree (interactive with fzf, or direct by name)"
    if not git rev-parse --git-dir &>/dev/null
        echo "cw: not inside a git repository" >&2
        return 1
    end

    set -l worktree_lines (git worktree list 2>/dev/null)
    if test (count $worktree_lines) -eq 0
        echo "cw: no worktrees found" >&2
        return 1
    end

    set -l current_dir (pwd -P)

    # Parallel arrays: paths, names, display lines
    set -l wt_paths
    set -l wt_names
    set -l wt_display

    for line in $worktree_lines
        set -l wt_path (string match -r '^(\S+)' -- $line)[2]
        set -l branch (string match -r '\[(.+)\]|\((.*)\)' -- $line)
        if test -n "$branch[2]"
            set branch $branch[2]
        else if test -n "$branch[3]"
            set branch "($branch[3])"
        else
            set branch "unknown"
        end
        set -l name (basename $wt_path)

        set -l marker "  "
        if test "$wt_path" = "$current_dir"
            set marker "* "
        end

        set -a wt_paths "$wt_path"
        set -a wt_names "$name"
        set -a wt_display (printf '%s%s\t%s\t%s' "$marker" "$name" "$branch" "$wt_path")
    end

    if test (count $argv) -ge 1
        # Direct mode: match by name
        set -l target $argv[1]
        for i in (seq (count $wt_names))
            if test "$wt_names[$i]" = "$target"
                cd "$wt_paths[$i]"
                return 0
            end
        end
        echo "cw: worktree '$target' not found" >&2
        return 1
    end

    # Interactive mode: fzf
    if not command -q fzf
        echo "cw: fzf is required for interactive mode (or pass a worktree name)" >&2
        return 1
    end

    # fzf line format: "marker+name <TAB> branch <TAB> path"
    # Show fields 1-2 (marker+name, branch), hide field 3 (path), use field 3 for preview
    set -l selected (printf '%s\n' $wt_display | fzf \
        --delimiter='\t' \
        --with-nth=1,2 \
        --height=~40% \
        --reverse \
        --no-multi \
        --header='Switch worktree (current: *)' \
        --preview='git -C {3} log --oneline --color=always -15 2>/dev/null || echo "no commits"' \
        --preview-window=right:50% \
        --bind='ctrl-d:preview-half-page-down,ctrl-u:preview-half-page-up' \
    )

    if test -z "$selected"
        return 0
    end

    # Extract path (third tab-delimited field)
    set -l wt_path (string split \t -- "$selected")[3]
    cd "$wt_path"
end
