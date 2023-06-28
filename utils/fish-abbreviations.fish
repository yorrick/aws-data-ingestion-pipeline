# those abbreviations will work only if ./deploy/ directory is added to your path
# "fish_add_path ./deploy/"
# or "PATH_add deploy" with direnv

# Then, source this file in your ~/.config/fish/config.fish file

abbr -a -g ma master_acc
abbr -a -g oa ops_acc
abbr -a -g ga game_acc
abbr -a -g ge game_env
abbr -a -g gea game_env_alias
abbr -a -g aa analytics_acc

abbr -a -g ce credentials environment
abbr -a -g cea credentials environment-alias
abbr -a -g ca credentials account
abbr -a -g cm credentials master-account
abbr -a -g co credentials ops-account
abbr -a -g caa credentials analytics-account
