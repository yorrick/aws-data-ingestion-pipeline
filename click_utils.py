import json
import os
import hcl2
from click import Tuple
from click.shell_completion import CompletionItem

from utils import get_ssm_parameter, AWSCliError


def read_tf_var_file(tf_var_file_path):
    with open(tf_var_file_path) as f:
        tfvars = dict(
            list(var_block.items())[0] for var_block in hcl2.load(f)["variable"]
        )

    return tfvars


class TerraformVarType(Tuple):
    def __init__(self, tf_var_file_path, ssm_parameters_prefix_callback):
        super().__init__(types=(str, str))
        self.tf_var_file_path = tf_var_file_path
        self.ssm_parameters_prefix_callback = ssm_parameters_prefix_callback

    def shell_complete(self, ctx, param, incomplete):
        tfvars = read_tf_var_file(self.tf_var_file_path)

        if ctx.parent.args[-1] == "--var":
            # fetch variable names
            return [
                CompletionItem(name, help=get_var_info_help(var_info))
                for name, var_info in tfvars.items()
            ]
        else:
            # fetch variable default and current values
            tf_var_name = ctx.parent.args[-1]
            tf_var = tfvars[tf_var_name]

            default_value = CompletionItem(
                serialize_value_for_completion(tf_var.get("default"), tf_var),
                help="Default value",
            )

            completions = {default_value.value: default_value}

            if get_tf_var_type(tf_var) == bool:
                true_value = CompletionItem(
                    serialize_value_for_completion(True, tf_var), help="True"
                )
                false_value = CompletionItem(
                    serialize_value_for_completion(False, tf_var), help="False"
                )
                completions[true_value.value] = true_value
                completions[false_value.value] = false_value

            try:
                tf_variable_value = get_ssm_parameter(
                    f"{self.ssm_parameters_prefix_callback()}/terraform_variables/{tf_var_name}"
                )["Value"]

                current_value = CompletionItem(
                    serialize_value_for_completion(tf_variable_value, tf_var),
                    help="Current value",
                )

                # import sys
                # print(f"current_value: {current_value}", file=sys.stderr)

                completions[current_value.value] = current_value
            except AWSCliError as e:
                pass
                # import sys
                # print(f"AWSCliError: {e}", file=sys.stderr)

            return sorted(list(completions.values()), key=lambda x: x.value)


def get_tf_var_type(tf_var):
    """
    Since we do not use Terraform to get variable type, we have to guess it from what we parsed in the variables file
    """
    if "type" in tf_var and tf_var["type"] == "${bool}":
        return bool
    elif "default" in tf_var:
        return type(tf_var["default"])
    else:
        return None


def serialize_value_for_completion(value, tf_variable_info):
    if isinstance(value, str):
        if tf_variable_info.get("type", "string").startswith("${list"):
            # TODO this only gets the first value of array for some reason
            return json.dumps(value.split(","), separators=(",", ":"))
        else:
            return value
    else:
        result = json.dumps(value, separators=(",", ":"))
        return result


def get_var_info_help(var_info):
    type_info = var_info.get("type")
    if type_info is not None:
        type_info = f"({type_info})"
    else:
        type_info = ""

    default_info = var_info.get("default")
    if default_info is not None:
        default_info = f"Default: {default_info}"
    else:
        default_info = ""

    return f"{var_info.get('description') or ''} {type_info} {default_info}"
