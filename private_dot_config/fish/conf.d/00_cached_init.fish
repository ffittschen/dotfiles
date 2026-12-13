function cached_init --description 'Source the output of `<command> <args>`, cached until the command changes'
    # Running a tool's init command costs a process spawn (or several, through psub) on every new
    # shell. The cache file is keyed on the resolved binary path, so a Homebrew upgrade, which
    # points the symlink at a new Cellar directory, starts a new cache, and on the arguments.
    set -l bin (command -s $argv[1]); or return 1
    set -l real (path resolve $bin)
    set -l key (string join -- ' ' $real $argv[2..] | string escape --style=var)
    set -l cache $__fish_cache_dir/cached_init/$key.fish
    if not test -s $cache; or test (path mtime $real) -gt (path mtime $cache)
        mkdir -p (path dirname $cache)
        if not command $argv >$cache.tmp
            rm -f $cache.tmp
            return 1
        end
        mv -f $cache.tmp $cache
    end
    source $cache
end
