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
        if not [ "$CURRENT_GIT_REPO" = "telemetry-poc" -o  "$CURRENT_GIT_REPO" = "hydra-telemetry-poc" ]
            echo "no"
        else
            echo "yes"
        end
    else
        echo "no"
    end
end

# https://github.com/IlanCosman/tide/wiki/Custom-items-%28prompt-segments%29
function _tide_item_telemetry_poc_environment_name
    set inside_repo_result (inside_telemetry_poc_repo)
    if not [ "$inside_repo_result" = "yes" ]
        return 0
    end

    if not string length -q -- "$ENVIRONMENT_NAME"
        _tide_print_item telemetry_poc_environment_name "<n/a>"
    else
        _tide_print_item telemetry_poc_environment_name "$ENVIRONMENT_NAME"
    end
end

funcsave -q _tide_item_telemetry_poc_environment_name
set -U tide_telemetry_poc_environment_name_color $PROMPT_COLOR
set -U tide_telemetry_poc_environment_name_bg_color $PROMPT_BG_COLOR



function _tide_item_telemetry_poc_environment_alias_name
    set inside_repo_result (inside_telemetry_poc_repo)
    if not [ "$inside_repo_result" = "yes" ]
        return 0
    end

    if not string length -q -- "$ENVIRONMENT_ALIAS_NAME"
        _tide_print_item telemetry_poc_environment_alias_name ""
    else
        _tide_print_item telemetry_poc_environment_alias_name "$ENVIRONMENT_ALIAS_NAME ->"
    end
end

funcsave -q _tide_item_telemetry_poc_environment_alias_name
set -U tide_telemetry_poc_environment_alias_name_color $PROMPT_COLOR
set -U tide_telemetry_poc_environment_alias_name_bg_color $PROMPT_BG_COLOR



function _tide_item_telemetry_poc_aws_region
    set inside_repo_result (inside_telemetry_poc_repo)
    if not [ "$inside_repo_result" = "yes" ]
        return 0
    end

    if not string length -q -- "$AWS_REGION"
        _tide_print_item telemetry_poc_aws_region "<n/a>"
    else
        #_tide_print_item telemetry_poc_aws_region "$AWS_REGION"
        #_tide_print_item telemetry_poc_aws_region (aws ec2 describe-availability-zones --output text --query 'AvailabilityZones[0].[RegionName]')
        _tide_print_item telemetry_poc_aws_region (aws configure list | grep region | awk '{print $2}')
    end
end

funcsave -q _tide_item_telemetry_poc_aws_region
set -U tide_telemetry_poc_aws_region_color $PROMPT_COLOR
set -U tide_telemetry_poc_aws_region_bg_color $PROMPT_BG_COLOR


function _tide_item_telemetry_poc_aws_account
    set inside_repo_result (inside_telemetry_poc_repo)
    if not [ "$inside_repo_result" = "yes" ]
        return 0
    end

    if not string length -q -- "$ACCOUNT_NAME"
        _tide_print_item telemetry_poc_aws_account "<n/a>"
    else
        _tide_print_item telemetry_poc_aws_account "$ACCOUNT_NAME"
    end
end

funcsave -q _tide_item_telemetry_poc_aws_account
set -U tide_telemetry_poc_aws_account_color $PROMPT_COLOR
set -U tide_telemetry_poc_aws_account_bg_color $PROMPT_BG_COLOR


set -U tide_right_prompt_items $tide_right_prompt_items telemetry_poc_environment_alias_name telemetry_poc_environment_name telemetry_poc_aws_account telemetry_poc_aws_region
