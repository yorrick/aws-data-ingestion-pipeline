from common import subprocess_run
import json


if __name__ == "__main__":
    outputs = json.loads(subprocess_run('terraform -chdir=deploy/game-pipeline output -json').stdout.decode('utf-8').rstrip('\n'))
    exports = [f'export {name.upper()}="{props["value"]}"' for name, props in outputs.items()]

    print('\n'.join(exports))
