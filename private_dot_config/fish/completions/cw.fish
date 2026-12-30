complete -c cw -f
complete -c cw -a '(__cw_worktree_names)'

function __cw_worktree_names
    git worktree list 2>/dev/null | while read -l line
        set -l wt_path (string match -r '^(\S+)' -- $line)[2]
        set -l branch (string match -r '\[(.+)\]|\((.*)\)' -- $line)
        if test -n "$branch[2]"
            set branch $branch[2]
        else if test -n "$branch[3]"
            set branch "($branch[3])"
        else
            set branch ""
        end
        set -l name (basename $wt_path)
        printf '%s\t%s\n' "$name" "$branch"
    end
end
