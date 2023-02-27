To use fish completion, you need to add ./deploy/ directory to your path ("fish_add_path ./deploy/" or "PATH_add deploy" with direnv).

Then, to run those commands (see https://click.palletsprojects.com/en/8.1.x/shell-completion/ for more info) to enable Click completion (disclaimer: this also works with bash and zsh, refer to the documentation above for more info because syntax is different):

```
echo "eval (env _CREDENTIALS_COMPLETE=fish_source credentials)" > ~/.config/fish/completions/credentials.fish
echo "eval (env _GAME_ENV_COMPLETE=fish_source game_env)" > ~/.config/fish/completions/game_env.fish
echo "eval (env _GAME_ENV_ALIAS_COMPLETE=fish_source game_env_alias)" > ~/.config/fish/completions/game_env_alias.fish
echo "eval (env _GAME_ACC_COMPLETE=fish_source game_acc)" > ~/.config/fish/completions/game_acc.fish
echo "eval (env _OPS_ACC_COMPLETE=fish_source ops_acc)" > ~/.config/fish/completions/ops_acc.fish
echo "eval (env _ANALYTICS_ACC_COMPLETE=fish_source analytics_acc)" > ~/.config/fish/completions/analytics_acc.fish
echo "eval (env _MASTER_ACC_COMPLETE=fish_source master_acc)" > ~/.config/fish/completions/master_acc.fish
echo "eval (env _SSO_COMPLETE=fish_source sso)" > ~/.config/fish/completions/sso.fish
```