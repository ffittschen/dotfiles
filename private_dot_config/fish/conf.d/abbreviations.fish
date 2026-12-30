if type -q eza
    abbr --add -g ls 'eza'
    abbr --add -g la 'eza --long --all'
end

if type -q bat
  abbr --add -g cat 'bat'
end

if type -q bundle
  abbr --add -g be 'bundle exec'
end

if type -q gittower
  abbr --add -g g 'gittower .'
end

abbr --add -g o 'open .'

if type -q gittower
  abbr --add -g bu 'brew update && brew upgrade && brew cleanup'
end

if type -q mise
  abbr --add -g mr 'mise run'
end
