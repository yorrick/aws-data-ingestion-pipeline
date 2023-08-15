# Defines prompt for Fish plugin Tide (https://github.com/IlanCosman/tide)
# Using Tide is interesting because of its asynchronous rendering that does not slow down the shell
# Sourcing this script in your ~/.config/fish/config.fish will add contextual information about the current AWS environment
# you are working with, at the right side of your prompt.


set PROMPT_COLOR bryellow
set PROMPT_BG_COLOR normal


function inside_telemetry_poc_repo
    set INSIDE_GIT_REPO (git rev-parse --is-inside-work-tree 2> /dev/null)
    if [ "$INSIDE_GIT_REPO" = "true" ]
        set CURRENT_GIT_REPO (basename (git rev-parse --show-toplevel))
        if not [ "$CURRENT_GIT_REPO" = "telemetry-poc" -o  "$CURRENT_GIT_REPO" = "hydra-telemetry-poc" -o "$CURRENT_GIT_REPO" = "hydra-telemetry-aws-ingest" ]
            echo "no"
        else
            echo "yes"
        end
    else
        echo "no"
    end
end



# https://github.com/IlanCosman/tide/wiki/Custom-items-%28prompt-segments%29
function _tide_item_telemetry_poc_app_context
    set inside_repo_result (inside_telemetry_poc_repo)
    if not [ "$inside_repo_result" = "yes" ]
        return 0
    end

    if not string length -q -- "$APP_CONTEXT"
        _tide_print_item telemetry_poc_app_context "<n/a>"
    else
        _tide_print_item telemetry_poc_app_context "$APP_CONTEXT"
    end
end

funcsave -q _tide_item_telemetry_poc_app_context
set -U tide_telemetry_poc_app_context_color $PROMPT_COLOR
set -U tide_telemetry_poc_app_context_bg_color $PROMPT_BG_COLOR



function _tide_item_active_poetry

    if not [ "$POETRY_ACTIVE" = "1" ]
        return 0
    end

    if [ "$HIDE_POETRY_ACTIVE" = "1" ]
        return 0
    end

    _tide_print_item active_poetry "(" (string split "/" (which python))[-3] ")"

end

funcsave -q _tide_item_active_poetry
set -U tide_active_poetry_color $PROMPT_COLOR
set -U tide_active_poetry_bg_color $PROMPT_BG_COLOR

set -U tide_right_prompt_items (printf '%s\n' $tide_right_prompt_items telemetry_poc_app_context active_poetry | sort | uniq)

