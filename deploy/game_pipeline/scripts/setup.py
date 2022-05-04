#!/usr/bin/env python3
import os
import click
import json
import sys

deploy_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir, os.pardir))
sys.path.insert(0, deploy_dir)

from utils import subprocess_run, env_add, env_drop


@click.command()
@click.argument('workspace-name')
@click.option('--pipeline-region', default='us-east-1', help='Region where the Terraform states will be stored')
@click.option('--exports-only', is_flag=True, help='Use this option to generate shell exports that you can source')
@click.option('--var-file', help='Terraform var file', type=click.Path(exists=True))
def setup(workspace_name, pipeline_region, exports_only, var_file):
    if exports_only:
        outputs = json.loads(
            subprocess_run('terraform -chdir=deploy/game_pipeline output -json').stdout.decode('utf-8').rstrip('\n'))
        exports = [f'export {name.upper()}="{props["value"]}"' for name, props in outputs.items()]
        print('\n'.join(exports))
        return

    click.echo(f'Setup pipeline resources in "{pipeline_region}" region\n')
    subprocess_run(f'terraform init --reconfigure -backend-config=bucket={os.environ["TERRAFORM_BACKEND_BUCKET"]}',
                   cwd='deploy/game_pipeline',
                   capture=False, env=env_drop('TF_WORKSPACE'))

    try:
        subprocess_run(f'terraform workspace new {workspace_name}')
    except Exception:
        # the workspace already exists
        pass

    var_file_option = f'--var-file {os.path.abspath(var_file)}' if var_file else ''
    subprocess_run(f'terraform apply -var pipeline_region={pipeline_region} {var_file_option}', cwd='deploy/game_pipeline',
                   capture=False, env=env_add(TF_WORKSPACE=workspace_name))





if __name__ == '__main__':
    setup()
